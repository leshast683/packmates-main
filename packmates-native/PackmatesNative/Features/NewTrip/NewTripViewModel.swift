import Foundation
import OSLog
import Supabase

enum TravelMode: String {
    case flying, car, train
}

/// CLLocationCoordinate2D isn't Equatable, so it can't drive a SwiftUI
/// `.onChange` directly — this tiny wrapper is.
struct TripCoordinate: Equatable {
    let latitude: Double
    let longitude: Double
}

@MainActor
@Observable
final class NewTripViewModel {
    var tripName = ""
    var destination = ""
    var selectedDestinationCountry: String?
    var destinationCoordinate: TripCoordinate?
    var travelMode: TravelMode?
    var fromDate = Date()
    var toDate = Date().addingTimeInterval(86400 * 7)
    var travelers = 1
    var selectedActivities: Set<PackingCategory> = []
    var notes = ""
    var airlineQuery = ""
    var selectedAirline: AirlineInfo?

    var suggestions: [OpenMeteoClient.GeocodingResult] = []
    /// "Catalonia, Spain" for the row that was picked. Six results can all
    /// be called "Barcelona", and picking any of them leaves the field
    /// reading "Barcelona" exactly as before — nothing on screen said
    /// which one was taken, or that the tap had registered at all.
    var selectedDestinationLabel: String?
    var weatherTags: [String] = []
    var isLoadingWeather = false
    var isSaving = false
    var errorMessage: String?

    private static let log = Logger(subsystem: "com.packmatesai.app", category: "NewTrip")

    var airlineMatches: [AirlineInfo] {
        AirlineData.search(airlineQuery)
    }

    /// Only the activity categories that are meaningful as trip-creation
    /// chips (matches newTrip.html's 15 activity-chip data-category
    /// values, same order) — not every ITEM_DB category (Essentials/
    /// Clothing/etc. aren't "activities" you pick).
    static let activityChipCategories: [PackingCategory] = [
        .beach, .hiking, .camping, .swimming, .snowSports, .gym,
        .businessTrip, .nightOut, .baby, .themePark, .festival,
        .roadTrip, .citySightseeing, .dining, .cruise,
    ]

    private var suppressNextDestinationChange = false
    private var suggestionsTask: Task<Void, Never>?
    private var weatherTask: Task<Void, Never>?
    private let tripRepository = TripRepository()
    private let packingStateRepository = PackingStateRepository()
    private let pexels = PexelsService()

    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    func destinationChanged() {
        // Picking a suggestion assigns `destination`, which fires the
        // field's own onChange — on web the equivalent `input` event
        // doesn't fire for a programmatic assignment. Without this guard,
        // choosing a result immediately threw away the country it had
        // just set and re-opened the dropdown underneath it.
        if suppressNextDestinationChange {
            suppressNextDestinationChange = false
            return
        }
        selectedDestinationLabel = nil
        selectedDestinationCountry = nil
        suggestionsTask?.cancel()
        guard !destination.trimmingCharacters(in: .whitespaces).isEmpty else {
            suggestions = []
            return
        }
        suggestionsTask = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            let results = await OpenMeteoClient.suggestions(for: destination, language: "en")
            guard !Task.isCancelled else { return }
            suggestions = results
        }
        scheduleWeatherFetch()
    }

    func selectSuggestion(_ suggestion: OpenMeteoClient.GeocodingResult) {
        suppressNextDestinationChange = destination != suggestion.name
        destination = suggestion.name
        let region = [suggestion.admin1, suggestion.country].compactMap { $0 }.joined(separator: ", ")
        selectedDestinationLabel = region.isEmpty ? nil : region
        selectedDestinationCountry = suggestion.country
        destinationCoordinate = TripCoordinate(latitude: suggestion.latitude, longitude: suggestion.longitude)
        suggestions = []
        scheduleWeatherFetch()
    }

    func datesChanged() {
        scheduleWeatherFetch()
    }

    private func scheduleWeatherFetch() {
        weatherTask?.cancel()
        let dest = destination.trimmingCharacters(in: .whitespaces)
        guard !dest.isEmpty else {
            weatherTags = []
            return
        }
        weatherTask = Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            isLoadingWeather = true
            defer { isLoadingWeather = false }

            guard let place = await OpenMeteoClient.geocodeLookup(city: dest, language: "en") else { return }
            guard !Task.isCancelled else { return }
            let from = Self.isoDateFormatter.string(from: fromDate)
            let to = Self.isoDateFormatter.string(from: toDate)
            guard let weather = await OpenMeteoClient.fetchWeather(latitude: place.latitude, longitude: place.longitude, startDate: from, endDate: to) else { return }
            guard !Task.isCancelled else { return }
            weatherTags = OpenMeteoClient.weatherToTags(weather)
        }
    }

    func selectAirline(_ airline: AirlineInfo) {
        selectedAirline = airline
        airlineQuery = airline.name
    }

    func clearAirline() {
        selectedAirline = nil
        airlineQuery = ""
    }

    func toggleActivity(_ category: PackingCategory) {
        if selectedActivities.contains(category) {
            selectedActivities.remove(category)
        } else {
            selectedActivities.insert(category)
        }
    }

    /// CSPRNG-backed (SecRandomCopyBytes), not a weak PRNG — matches
    /// generateInviteCode()'s rationale even though brute-forcing an
    /// 8-char code from this alphabet is infeasible regardless.
    private static func generateInviteCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        func segment() -> String {
            var bytes = [UInt8](repeating: 0, count: 4)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            return String(bytes.map { chars[Int($0) % chars.count] })
        }
        return "\(segment())-\(segment())"
    }

    func save() async -> Bool {
        guard !destination.trimmingCharacters(in: .whitespaces).isEmpty else {
            errorMessage = "Please enter a destination."
            return false
        }
        isSaving = true
        defer { isSaving = false }

        do {
            let userId = try await supabase.auth.session.user.id
            let tripId = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
            let inviteCode = Self.generateInviteCode()
            let trimmedDestination = destination.trimmingCharacters(in: .whitespaces)
            // Same query newTrip.html's fetchCityImage() uses - the hero
            // card (HeroCardView) otherwise just shows a plain navy
            // background with no photo at all, unlike the web app's.
            let imageUrl = await pexels.photoURL(for: "\(trimmedDestination) city travel")

            let trip = Trip(
                id: tripId,
                name: tripName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : tripName,
                destination: trimmedDestination,
                destinationLang: "en",
                destinationCountry: selectedDestinationCountry,
                fromDate: Self.isoDateFormatter.string(from: fromDate),
                toDate: Self.isoDateFormatter.string(from: toDate),
                travelers: travelers,
                activityCategories: Self.activityChipCategories.filter { selectedActivities.contains($0) }.map(\.rawValue),
                activities: [],
                notes: notes.isEmpty ? nil : notes,
                airline: (selectedAirline?.name ?? (airlineQuery.trimmingCharacters(in: .whitespaces).isEmpty ? nil : airlineQuery)).map(AirlineName.init),
                travelMode: travelMode?.rawValue,
                inviteCode: inviteCode,
                weatherTags: weatherTags,
                createdAt: ISO8601DateFormatter().string(from: Date()),
                ownerEmail: try? await supabase.auth.session.user.email,
                imageUrl: imageUrl
            )

            try await tripRepository.saveTrip(trip, ownerId: userId)
            await packingStateRepository.save(tripId: tripId, userId: userId, state: PackingState())

            /* Start the AI refinement now rather than when the packing list
               is first opened, so quantities are already tuned by the time
               anyone looks. Detached and not awaited: the row lands in
               trip_packing_hints a few seconds later and the packing list
               reads it whenever it gets there, so there's no reason to hold
               up navigation for it. Failure is silent and costs nothing —
               the deterministic list is complete on its own, and
               PackingListViewModel retries once if no hints exist. */
            let hintsService = PackingHintsService()
            Task.detached { _ = try? await hintsService.refine(trip: trip) }

            /* The trip you just made is the one you want to be looking at —
               web lands on its tripPreview straight after saving. The
               Packing tab resolves its trip from this saved id, once, in a
               `.task` that doesn't run again, so without the notification a
               new trip didn't show up there until the app was restarted. */
            LastTripStore.set(tripId, userId: userId)
            NotificationCenter.default.post(name: .tripsDidChange, object: nil)

            /* Same one-off push newTrip.html makes right after saving. The
               app had no equivalent, so creating a trip was the one thing
               you'd expect to see in the feed and never did. */
            await NotificationChecks.shared.record(
                type: .trip,
                text: LanguageManager.shared.tr("newTrip.tripCreatedNotification", ["destination": trimmedDestination]),
                tripName: trip.name ?? trimmedDestination,
                dedupId: "trip_created_\(tripId)"
            )

            return true
        } catch {
            /* The user-facing string is deliberately generic, but swallowing
               the underlying error entirely made "Create Trip does nothing"
               undiagnosable — there was no record anywhere of *why* the
               upsert failed (RLS, a CHECK constraint, an expired session, no
               network). Log the real one; it costs nothing and it's the only
               trace that survives. */
            /* `.public` on the full error put the request URL and response
               headers into the unified log in the clear, readable by
               anyone who attaches the device. The summary is public
               because that's the part worth reading; anything else stays
               redacted by default. */
            Self.log.error("save failed: \(ErrorLogService.describe(error), privacy: .public)")
            /* OSLog only helps if someone has the device attached. This is
               the same failure reported where it can actually be seen. */
            ErrorLogService.shared.report(error, page: "NewTrip.save",
                                          context: ["destination": destination])
            errorMessage = LanguageManager.shared.tr("newTrip.saveError")
            return false
        }
    }
}
