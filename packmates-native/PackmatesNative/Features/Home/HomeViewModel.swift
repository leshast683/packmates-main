import Foundation
import Supabase

@MainActor
@Observable
final class HomeViewModel {
    enum TimeOfDay: String {
        case morning, afternoon, evening

        var greetingKey: String {
            switch self {
            case .morning: "dash.greeting.morning"
            case .afternoon: "dash.greeting.afternoon"
            case .evening: "dash.greeting.evening"
            }
        }

        var iconName: String {
            switch self {
            case .morning: "morning"
            case .afternoon: "afternoon"
            case .evening: "evening"
            }
        }

        static var now: TimeOfDay {
            let hour = Calendar.current.component(.hour, from: Date())
            return hour < 12 ? .morning : hour < 18 ? .afternoon : .evening
        }
    }

    private(set) var trips: [OwnedTrip] = []
    private(set) var isLoading = false
    var errorMessage: String?

    private(set) var currentTrip: OwnedTrip?
    private(set) var userGender: Gender = ""
    private(set) var firstName = "Traveler"
    /// The whole stored name, kept alongside `firstName` because the avatar
    /// shows one initial per word ("Alex Stoliarchuk" -> "AS") while the
    /// greeting stays on the first name alone.
    private(set) var fullName = "Traveler"
    private(set) var avatarImageData: Data?
    let timeOfDay = TimeOfDay.now

    private(set) var statTrips = 0
    private(set) var statPacked = 0
    private(set) var statDestinations = 0

    private(set) var heroPackedCount = 0
    private(set) var heroTotalSuggested = 0
    private(set) var heroPct = 0

    private(set) var weather: DashboardWeatherService.CurrentWeather?
    private(set) var popularItems: [PopularItem] = []
    let exploreDestinations = DiscoverContentLoader.destinations
    let videoURL = HomeViewModel.randomVideoURL()

    private let tripRepository = TripRepository()
    private let packingStateRepository = PackingStateRepository()
    private let profileRepository = ProfileRepository()
    private let dashboardWeatherService = DashboardWeatherService()
    private let pexels = PexelsService()
    private let weatherService = WeatherService()

    /// Sorted newest-first, with active/upcoming trips always ahead of
    /// past ones — matches index.js's `tripsGrid` ordering exactly.
    var sortedTrips: [OwnedTrip] {
        trips.reversed().sorted { isPast($0.trip) == isPast($1.trip) ? false : !isPast($0.trip) }
    }

    /// Resolves a `HomeRoute`'s trip id back to the live trip.
    func trip(withId id: String) -> Trip? {
        trips.first { $0.trip.id == id }?.trip ?? (currentTrip?.trip.id == id ? currentTrip?.trip : nil)
    }

    func isPast(_ trip: Trip) -> Bool {
        guard let toDate = trip.toDate, let date = Self.dateOnlyFormatter.date(from: toDate) else { return false }
        return date.addingTimeInterval(23 * 3600 + 59 * 60 + 59) < Date()
    }

    func daysAway(_ trip: Trip) -> Int? {
        guard let fromDate = trip.fromDate, let date = Self.dateOnlyFormatter.date(from: fromDate) else { return nil }
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let startOfTarget = Calendar.current.startOfDay(for: date)
        return Calendar.current.dateComponents([.day], from: startOfToday, to: startOfTarget).day
    }

    private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        guard let userId = try? await supabase.auth.session.user.id else {
            errorMessage = "Couldn't load your trips. Pull to refresh to try again."
            return
        }

        async let fetchedTrips = try? tripRepository.fetchTrips()
        async let fetchedProfile = try? profileRepository.fetch(userId: userId)
        trips = await fetchedTrips ?? []
        let profile = await fetchedProfile

        firstName = Self.firstName(from: profile?.name)
        let storedName = profile?.name?.trimmingCharacters(in: .whitespaces) ?? ""
        fullName = storedName.isEmpty ? firstName : storedName
        userGender = profile?.gender ?? ""
        /* Warm the cache PackingListViewModel's init reads. It can only
           seed itself (and skip its spinner) if a userId is already known,
           and until now the only thing that set one was the packing list's
           own load() — so the first "Full Packing List" of a session always
           showed a spinner even though Home had just fetched that very
           trip's state a moment earlier. */
        if let userId = try? await supabase.auth.session.user.id {
            ProfileGenderCache.userId = userId
            ProfileGenderCache.gender = userGender
        }
        if let avatar = profile?.avatar, let data = Self.decodeDataURL(avatar) {
            avatarImageData = data
        }

        selectCurrentTrip(userId: userId)
        await computeStats()
        await backfillMissingTripImage()

        if let trip = currentTrip?.trip {
            popularItems = PopularItemsData.shownItems(for: trip.activityCategories)
            async let heroProgress: Void = loadHeroProgress(trip: trip, userId: userId)
            async let fetchedWeather = dashboardWeatherService.weather(for: trip.destination, language: trip.destinationLang)
            await heroProgress
            weather = await fetchedWeather
        } else {
            popularItems = PopularItemsData.shownItems(for: [])
            weather = nil
        }
    }

    private func selectCurrentTrip(userId: UUID) {
        if let savedId = LastTripStore.get(userId: userId), let match = trips.first(where: { $0.id == savedId }) {
            currentTrip = match
            return
        }
        // No saved selection yet: default to the most recently created
        // trip (matches auth.js's own backfill-into-pm_trips behavior for
        // a brand-new session) and persist it immediately.
        if let fallback = trips.last {
            currentTrip = fallback
            LastTripStore.set(fallback.id, userId: userId)
        } else {
            currentTrip = nil
        }
    }

    /// A trip saved before NewTripViewModel fetched a Pexels photo at
    /// creation time (or one created by an older client build) has
    /// imageUrl == nil forever otherwise - HeroCardView just shows a
    /// plain navy background with no photo, unlike the web app's. Fills
    /// it in for display immediately; only actually persists it back
    /// (RLS: trips can only ever be written by their owner) when this
    /// user owns the trip, not just a joined member viewing it.
    private func backfillMissingTripImage() async {
        guard let owned = currentTrip, owned.trip.imageUrl == nil, !owned.trip.destination.isEmpty else { return }
        guard let url = await pexels.photoURL(for: "\(owned.trip.destination) city travel") else { return }

        var updatedTrip = owned.trip
        updatedTrip.imageUrl = url
        let updatedOwned = OwnedTrip(trip: updatedTrip, ownerId: owned.ownerId)
        currentTrip = updatedOwned
        if let idx = trips.firstIndex(where: { $0.id == owned.id }) {
            trips[idx] = updatedOwned
        }

        if let userId = try? await supabase.auth.session.user.id, userId == owned.ownerId {
            try? await tripRepository.saveTrip(updatedTrip, ownerId: owned.ownerId)
        }
    }

    private func loadHeroProgress(trip: Trip, userId: UUID) async {
        // Match PackingListViewModel's own listGender upgrade exactly - a
        // trip genuinely shared with another real member unions both
        // genders there, so the hero ring's total has to use the same
        // list or it'll show a different total/pct than the Packing tab
        // for the same trip (this is exactly the "inconsistent item
        // counts" bug the reviewer originally reported).
        /* Warms (and persists) the live-forecast override before counting.
           TripProfileBuilder reads it from the per-trip store, but until
           something fetches it that store is empty on a fresh install —
           so the ring said 90 until the packing list had been opened once
           and then quietly became 92. */
        _ = await weatherService.liveFlags(for: trip)

        var listGender = userGender
        if let members = try? await tripRepository.fetchTripMembers(tripId: trip.id),
           members.contains(where: { $0.userId != userId }) {
            listGender = PackingListEngine.sharedGender(forMemberGenders: members.map(\.gender), myGender: userGender)
        }
        let (packed, total) = await Self.packedAndTotal(trip: trip, userId: userId, userGender: listGender, packingStateRepository: packingStateRepository)
        heroPackedCount = packed
        heroTotalSuggested = total
        heroPct = Self.calcPct(packed: packed, total: total)
    }

    private func computeStats() async {
        statTrips = trips.count
        statDestinations = Set(trips.map(\.trip.destination).filter { !$0.isEmpty }).count

        guard let userId = try? await supabase.auth.session.user.id else { return }
        var total = 0
        for owned in trips {
            // Cache-first — see BadgeLevelsService for why.
            let state = await packingStateRepository.currentState(tripId: owned.id, userId: userId)
            total += state?.itemState.values.filter(\.packed).count ?? 0
        }
        statPacked = total
    }

    static func packedAndTotal(trip: Trip, userId: UUID, userGender: Gender, packingStateRepository: PackingStateRepository) async -> (packed: Int, total: Int) {
        /* A missing or unreadable packing_state row used to short-circuit to
           (0, 0), which rendered as "0 of 0" for a trip nobody had opened
           yet — as if it had no items rather than none packed. Only `packed`
           depends on that row; the total is the engine's, and it's knowable
           from the trip alone. */
        let state = await packingStateRepository.currentState(tripId: trip.id, userId: userId)
            ?? PackingState(itemState: [:], dismissed: [], customItems: [:], finished: false)
        let profile = TripProfileBuilder.build(
            TripProfileInput(destination: trip.destination, fromDate: trip.fromDate, destinationCountry: trip.destinationCountry, activityCategories: trip.activityCategories, id: trip.id, weatherTags: trip.weatherTags)
        )
        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: userGender, dismissed: state.dismissed, customItems: state.customItems)
        /* Both numbers from the packing list when it has counted this trip,
           because it knows the resolved list gender and has the live
           forecast; this recomputation has neither. Taking only the total
           from it and counting packed here was the bug — `itemState` holds
           packed items that aren't suggested (anything off the AI shelf,
           anything that stopped being suggested after a trip edit), so the
           ring could read higher than the packing list, or past its own
           total. The fallback counts both over the same keys. */
        if let stored = SuggestedTotalStore.get(tripId: trip.id),
           let storedPacked = SuggestedTotalStore.getPacked(tripId: trip.id) {
            return (storedPacked, stored)
        }
        let packedCount = keys.filter { state.itemState[$0]?.packed == true }.count
        return (packedCount, keys.count)
    }

    /// Mirrors PackingMath.calcPackedPct — percentage of suggested items
    /// actually packed, 0 when there's nothing to pack yet.
    static func calcPct(packed: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return min(100, Int((Double(packed) / Double(total) * 100).rounded()))
    }

    private static func firstName(from fullName: String?) -> String {
        guard let raw = fullName?.split(separator: " ").first, !raw.isEmpty else { return "Traveler" }
        return raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
    }

    private static func decodeDataURL(_ dataURL: String) -> Data? {
        guard let commaIndex = dataURL.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(dataURL[dataURL.index(after: commaIndex)...]))
    }

    /// The web app's video card streams one of 11 bundled local mp4s,
    /// picked once per page load (img/hero-*.mp4) — native streams the
    /// same files from the live site rather than bundling ~50MB of video
    /// into the app binary, since nothing about the visual result differs.
    private static func randomVideoURL() -> URL {
        let names = [
            "hero-ready-to-start", "hero-desert-dunes", "hero-alpine-village", "hero-lake-dusk",
            "hero-palm-grove", "hero-colosseum-night", "hero-san-francisco", "hero-emerald-lake",
            "hero-budapest", "hero-cherry-blossom", "hero-speedboat-turquoise",
        ]
        let name = names.randomElement() ?? "hero-forest-compressed"
        return URL(string: "https://packmatesai.com/img/\(name).mp4")!
    }

    @discardableResult
    /// Port of index.js's `switchToTrip()`: tapping a trip that is not
    /// the current one makes it current, rather than opening it.
    ///
    /// Native had no equivalent — every card navigated to the trip
    /// overview regardless — so the only trip anyone could make active
    /// was whichever one the app had already chosen. The hero card, the
    /// progress ring, the weather card and the Packing tab all resume
    /// from `currentTrip`, which left those stuck on a trip the person
    /// could not change.
    ///
    /// Reloads rather than patching state in place, which is what web
    /// does with its `location.reload()`: the hero photo, the forecast
    /// and the packed counts are all derived from the current trip, and
    /// setting the field alone would leave them showing the old one.
    func makeCurrent(_ owned: OwnedTrip) async {
        guard let userId = try? await supabase.auth.session.user.id,
              owned.id != currentTrip?.id else { return }
        LastTripStore.set(owned.id, userId: userId)
        currentTrip = owned
        await load()
        // The Packing tab resumes from the same saved trip and looks it
        // up once, so it has to be told the choice changed.
        NotificationCenter.default.post(name: .tripsDidChange, object: nil)
    }

    func deleteOrLeaveTrip(_ trip: OwnedTrip) async -> Bool {
        do {
            guard let userId = try? await supabase.auth.session.user.id else { return false }
            let wasOwner = try await tripRepository.deleteOrLeaveTrip(trip.id, currentUserId: userId)
            trips.removeAll { $0.id == trip.id }
            // The deleted trip can still be the saved selection, which is
            // what the hero card and the Packing tab both resume from.
            // Drop it, reload so another trip takes its place, and tell
            // the Packing tab (its own lookup runs once per launch).
            if LastTripStore.get(userId: userId) == trip.id {
                LastTripStore.clear(userId: userId)
            }
            if currentTrip?.id == trip.id { currentTrip = nil }
            await load()
            NotificationCenter.default.post(name: .tripsDidChange, object: nil)
            return wasOwner
        } catch {
            errorMessage = "Couldn't remove this trip. Please try again."
            return false
        }
    }
}
