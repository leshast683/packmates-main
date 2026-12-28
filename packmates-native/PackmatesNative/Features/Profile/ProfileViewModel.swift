import Foundation
import SwiftUI
import Supabase

struct TravelStyleTag: Identifiable {
    let id = UUID()
    let label: String
    let iconAsset: String
    let tint: Color
}

struct ProfileRecentTrip: Identifiable {
    var id: String { trip.id }
    let trip: Trip
    let packed: Int
    let total: Int
}

struct TimelineEntry: Identifiable {
    var id: String { trip.id }
    let trip: Trip
    let colorHex: String
    let iconAsset: String?
}

struct AIInsight: Identifiable {
    let id = UUID()
    let iconAsset: String?
    let text: String
}

@MainActor
@Observable
final class ProfileViewModel {
    var profile = Profile()
    var isLoading = true
    var errorMessage: String?
    /// True once the profile has loaded at least once this session.
    private var didLoadProfile = false
    var badgeTier: BadgeTier = BadgeLevels.tiers[0]
    /// Lifetime, across every trip. Drives the level bar and nothing else.
    var totalItemsPacked = 0
    /// What the "Items Packed · Current trip" card shows.
    ///
    /// It used to show `totalItemsPacked`, which is the lifetime figure —
    /// so the card read one number and its own subtitle promised another.
    /// Invisible with one trip, wrong with two. profile.html has always
    /// counted the current trip here.
    var currentTripPacked = 0
    var isSaving = false
    var isDeletingAccount = false
    var statTrips = 0
    var statDestinations = 0
    var statPackmates = 0
    /// Community Travelers the user tapped "+ Packmate" on in Discover.
    /// profile.html lists these alongside the real packmates; native
    /// previously skipped them, which is why the stat and the "View all"
    /// sheet could disagree once the stat started counting them.
    var followedTravelers: [CommunityTraveler] = []

    var heroPhotoURL: String?
    var packingStreakValue = 0
    var packingStreakLabel = "Keep it up!"
    var travelStyleTags: [TravelStyleTag] = []
    var recentTrips: [ProfileRecentTrip] = []
    var timelineGroups: [(year: String, entries: [TimelineEntry])] = []
    var aiInsights: [AIInsight] = []

    var currentPassword = ""
    var newPassword = ""
    var confirmPassword = ""
    var passwordChangeMessage: String?
    var passwordChangeSucceeded = false

    var packmates: [TripRepository.Packmate] = []
    var isLoadingPackmates = false

    private let profileRepository = ProfileRepository()
    private let badgeLevelsService = BadgeLevelsService()
    private let authService = AuthService()
    private let tripRepository = TripRepository()
    private let discoverRepository = DiscoverRepository()
    private(set) var userId: UUID?
    private(set) var userEmail: String?

    /// Port of profile.html's openPackmatesModal() — loaded on demand when
    /// the packmates meta row is actually tapped, not eagerly on every
    /// profile load.
    private func loadFollowedTravelers() async {
        guard let userId = try? await supabase.auth.session.user.id else {
            followedTravelers = []
            return
        }
        /* Lowercased on both sides. A follow key is either a demo
           traveler's avatar code ("SM") or a real user's uuid — and Swift's
           UUID.uuidString is UPPERCASE while Postgres hands uuids back
           lowercase, so a row written by the web app never matched one
           written here. Measured: 9 stored keys, only the 5 avatar codes
           matched; every uuid-keyed follow was silently dropped. */
        let keys = Set(await discoverRepository.followedKeys(userId: userId).map { $0.lowercased() })
        guard !keys.isEmpty else { followedTravelers = []; return }
        /* Real opted-in travelers first, then the demo ones — the same two
           sources Discover shows, so anyone you could tap "+ Packmate" on
           there can appear here. A key with no traveler behind it (someone
           who has since opted out) is simply skipped. */
        let real = await discoverRepository.fetchRealTravelers()
        let all = real + DiscoverContentLoader.demoTravelers
        var seen = Set<String>()
        followedTravelers = all.filter { traveler in
            let key = traveler.followKey.lowercased()
            guard keys.contains(key), !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
    }

    func loadPackmates() async {
        isLoadingPackmates = true
        defer { isLoadingPackmates = false }
        packmates = (try? await tripRepository.fetchMyPackmates()) ?? []
    }

    static let availableLanguages = [
        ("en", "English"), ("es", "Español"), ("uk", "Українська"), ("pt", "Português"),
        ("de", "Deutsch"), ("fr", "Français"), ("ja", "日本語"),
    ]

    func load() async {
        isLoading = true
        defer { isLoading = false }
        guard let session = try? await supabase.auth.session else { return }
        userId = session.user.id
        userEmail = session.user.email
        do {
            profile = try await profileRepository.fetch(userId: session.user.id)
            didLoadProfile = true
        } catch {
            /* load() also runs on every packing/packmate change, so a
               blip on one of those refreshes used to raise a modal about
               a profile that is already on screen and perfectly fine.
               Only the case where there is genuinely nothing to show is
               worth telling the user about; the rest is logged. */
            ErrorLogService.shared.report(error, page: "Profile.load", context: [:])
            if !didLoadProfile {
                errorMessage = "Couldn't load your profile. Please try again."
            }
        }
        totalItemsPacked = await badgeLevelsService.totalItemsPacked(userId: session.user.id)
        badgeTier = BadgeLevels.tier(for: totalItemsPacked)
        /* This runs on launch and again on every packing change (Profile
           re-loads on .packingStateDidChange), which makes it the one
           place that always has a fresh total — the same reason web hangs
           checkBadgeLevelUp() off its own recount. */
        if let advanced = BadgeLevelUpTracker.tierIfAdvanced(to: badgeTier, userId: session.user.id) {
            NotificationCenter.default.post(name: .badgeLevelDidAdvance, object: advanced)
        }

        let tripRepository = TripRepository()
        let owned = (try? await tripRepository.fetchTrips()) ?? []
        let trips = owned.map(\.trip)
        statTrips = trips.count
        statDestinations = Set(trips.map(\.destination).filter { !$0.isEmpty }).count

        let packingStateRepository = PackingStateRepository()
        var states: [String: PackingState] = [:]
        for t in owned {
            // Cache-first — see BadgeLevelsService for why.
            if let state = await packingStateRepository.currentState(tripId: t.id, userId: session.user.id) {
                states[t.id] = state
            }
        }

        computeCurrentTripPacked(userId: session.user.id, states: states)
        heroPhotoURL = Self.mostRelevantTrip(trips)?.imageUrl
        computePackingStreak(trips: trips)
        computeTravelStyle(trips: trips)
        computeRecentTrips(trips: trips, states: states)
        computeTimeline(trips: trips)
        computeAIInsights(trips: trips, states: states)

        var packmates = Set<UUID>()
        for t in owned {
            if let members = try? await tripRepository.fetchTripMembers(tripId: t.id) {
                for m in members where m.userId != session.user.id { packmates.insert(m.userId) }
            }
        }
        /* Real trip-mates PLUS Discover follows, matching profile.html,
           which stitches the two together. Counting only the real ones
           meant tapping "+ Packmate" in Discover never moved this — and
           the list has to carry the same people, or the count and the
           "View all" sheet contradict each other. */
        await loadFollowedTravelers()
        statPackmates = packmates.count + followedTravelers.count
    }

    private static let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// Web's "currentTrip" equivalent for the hero photo - the soonest
    /// upcoming trip, or the most recently created one if none are
    /// upcoming.
    private static func mostRelevantTrip(_ trips: [Trip]) -> Trip? {
        let today = Calendar.current.startOfDay(for: Date())
        let upcoming = trips
            .compactMap { t -> (Trip, Date)? in
                guard let from = t.fromDate, let d = dateOnlyFormatter.date(from: from), d >= today else { return nil }
                return (t, d)
            }
            .sorted { $0.1 < $1.1 }
        return upcoming.first?.0 ?? trips.last
    }

    /// Port of profile.html's loadStreakAndLevel() streak calculation.
    private func computePackingStreak(trips: [Trip]) {
        if let current = Self.mostRelevantTrip(trips), let from = current.fromDate,
           let date = Self.dateOnlyFormatter.date(from: from) {
            let daysTo = Calendar.current.dateComponents([.day], from: Date(), to: date).day ?? 0
            if daysTo > 0 && daysTo <= 365 {
                packingStreakValue = daysTo
                packingStreakLabel = "Days to trip"
                return
            }
        }
        packingStreakValue = min(trips.count * 7, 99)
        packingStreakLabel = "Keep it up!"
    }

    /// Port of profile.html's loadTravelStyle() STYLE_MAP.
    private func computeTravelStyle(trips: [Trip]) {
        var counts: [String: Int] = [:]
        for t in trips {
            for category in t.activityCategories { counts[category, default: 0] += 1 }
        }
        let styleMap: [String: (labelKey: String, icon: String, tint: Color)] = [
            "Beach": ("profile.travelStyle.beachLover", "activity_beach", Brand.tealA),
            "Hiking": ("profile.travelStyle.adventureSeeker", "activity_hiking", Color(hex: "ea580c")),
            "Camping": ("profile.travelStyle.camper", "activity_camping", Brand.green),
            "Gym": ("profile.travelStyle.fitnessFan", "activity_gym", Color(hex: "2563eb")),
            "Swimming": ("profile.travelStyle.waterLover", "activity_swimming", Brand.tealA),
            "Snow Sports": ("profile.travelStyle.snowSeeker", "activity_snowsports", Color(hex: "2563eb")),
            "Business Trip": ("profile.travelStyle.businessTraveler", "activity_business", Color(hex: "7c3aed")),
            "Night Out": ("profile.travelStyle.nightExplorer", "activity_nightout", Color(hex: "7c3aed")),
            "Baby": ("profile.travelStyle.familyTraveler", "activity_baby", Color(hex: "db2777")),
            "Theme Park": ("profile.travelStyle.thrillSeeker", "activity_themepark", Color(hex: "ea580c")),
            "Festival": ("profile.travelStyle.festivalGoer", "activity_festival", Color(hex: "db2777")),
            "Road Trip": ("profile.travelStyle.roadWarrior", "activity_roadtrip", Color(hex: "ea580c")),
            "City Sightseeing": ("profile.travelStyle.cityExplorer", "activity_sightseeing", Color(hex: "2563eb")),
            "Dining": ("profile.travelStyle.foodLover", "activity_dining", Color(hex: "db2777")),
        ]
        travelStyleTags = counts.sorted { $0.value > $1.value }.prefix(6).compactMap { category, _ in
            guard let m = styleMap[category] else { return nil }
            return TravelStyleTag(label: LanguageManager.shared.tr(m.labelKey), iconAsset: m.icon, tint: m.tint)
        }
    }

    /// The "Items Packed · Current trip" card, which means the trip the
    /// Packing tab would resume — profile.html reads `currentTrip` for
    /// exactly this, and LastTripStore is this app's `currentTrip`.
    ///
    /// Falls back to whatever the packing list last counted; recomputing
    /// here would need the trip's resolved list gender and its live
    /// forecast, neither of which this screen has.
    private func computeCurrentTripPacked(userId: UUID, states: [String: PackingState]) {
        guard let tripId = LastTripStore.get(userId: userId) else {
            currentTripPacked = 0
            return
        }
        currentTripPacked = SuggestedTotalStore.getPacked(tripId: tripId)
            ?? states[tripId]?.itemState.values.filter(\.packed).count
            ?? 0
    }

    /// Port of profile.html's loadRecentTrips() - 4 most recent trips with
    /// their packed/total item counts.
    ///
    /// `total` is the number of items the engine SUGGESTS for the trip, not
    /// the number the user has interacted with. It used to be
    /// `itemState.count`, which only counts rows the user had touched, and
    /// that produced two wrong readings at once: a trip nobody had opened
    /// yet showed "0 of 0" instead of its real list length, and a trip where
    /// every touched item happened to be packed showed "90 of 90" — 100% —
    /// while the Home hero ring said 87% for the same trip, because the ring
    /// was already counting suggested items. Same source for both now.
    private func computeRecentTrips(trips: [Trip], states: [String: PackingState]) {
        let sorted = trips.sorted { ($0.fromDate ?? "") > ($1.fromDate ?? "") }.prefix(4)
        recentTrips = sorted.map { t in
            let state = states[t.id]
            let itemState = state?.itemState ?? [:]
            // Named tripProfile, not profile: `profile` is this view model's
            // own user Profile, and shadowing it here is what made
            // `profile.gender` resolve against the wrong type.
            let tripProfile = TripProfileBuilder.build(
                TripProfileInput(
                    destination: t.destination, fromDate: t.fromDate,
                    destinationCountry: t.destinationCountry,
                    activityCategories: t.activityCategories,
                    id: t.id, weatherTags: t.weatherTags
                )
            )
            let suggested = PackingListEngine.suggestedItemKeys(
                profile: tripProfile,
                userGender: profile.gender ?? "",
                dismissed: state?.dismissed ?? [],
                customItems: state?.customItems ?? [:]
            )
            /* Prefer what the packing list itself last counted — it knows
               the trip's resolved list gender and has the live forecast
               in hand, neither of which this recomputation does. The
               engine count stays as the fallback for a trip whose list
               has never been opened.
               Both numbers come from there together: taking the total from
               the packing list while counting packed from every entry in
               itemState mixed two different sets, and `itemState` holds
               packed items the list doesn't suggest — anything off the AI
               shelf, anything a trip edit stopped suggesting. That read
               high, and could read past the total. */
            let total: Int, packed: Int
            if let storedTotal = SuggestedTotalStore.get(tripId: t.id),
               let storedPacked = SuggestedTotalStore.getPacked(tripId: t.id) {
                // Taken together or not at all — one from each source would
                // be the same mixing of sets this is meant to stop.
                (total, packed) = (storedTotal, storedPacked)
            } else {
                total = suggested.count
                packed = suggested.filter { itemState[$0]?.packed == true }.count
            }
            return ProfileRecentTrip(trip: t, packed: packed, total: total)
        }
    }

    /// Port of profile.html's loadTimeline() - grouped by year, newest
    /// first, with a rotating color per entry and the trip's first
    /// activity's icon on the timeline dot.
    private func computeTimeline(trips: [Trip]) {
        let colors = ["7cc63e", "4a90d9", "e67e22", "9b59b6", "e74c3c", "1abc9c"]
        let actIcon: [String: String] = [
            "Beach": "activity_beach", "Hiking": "activity_hiking", "Camping": "activity_camping",
            "Gym": "activity_gym", "Swimming": "activity_swimming", "Snow Sports": "activity_snowsports",
            "Business Trip": "activity_business", "Night Out": "activity_nightout", "Baby": "activity_baby",
            "Theme Park": "activity_themepark", "Festival": "activity_festival", "Road Trip": "activity_roadtrip",
            "City Sightseeing": "activity_sightseeing", "Dining": "activity_dining",
        ]
        let sorted = trips.sorted { ($0.fromDate ?? "") > ($1.fromDate ?? "") }
        var byYear: [String: [Trip]] = [:]
        var yearOrder: [String] = []
        for t in sorted {
            let year: String
            if let from = t.fromDate, let d = Self.dateOnlyFormatter.date(from: from) {
                year = String(Calendar.current.component(.year, from: d))
            } else {
                year = "Upcoming"
            }
            if byYear[year] == nil { yearOrder.append(year) }
            byYear[year, default: []].append(t)
        }
        var idx = 0
        timelineGroups = yearOrder.map { year in
            let entries = (byYear[year] ?? []).map { t -> TimelineEntry in
                let color = colors[idx % colors.count]
                idx += 1
                let firstActivity = t.activityCategories.first
                return TimelineEntry(trip: t, colorHex: color, iconAsset: firstActivity.flatMap { actIcon[$0] })
            }
            return (year, entries)
        }
    }

    /// Port of profile.html's loadAiInsights(): "always pack" (most
    /// frequently packed item), "also pack" (next distinct frequent item),
    /// "most packed item" (by packed count), "favorite destination" (most
    /// frequent destination).
    private func computeAIInsights(trips: [Trip], states: [String: PackingState]) {
        var itemCounts: [String: Int] = [:]
        var itemPacked: [String: Int] = [:]
        for state in states.values {
            for (name, item) in state.itemState {
                itemCounts[name, default: 0] += 1
                if item.packed { itemPacked[name, default: 0] += 1 }
            }
        }
        func cleanName(_ key: String) -> String {
            let bare = key.components(separatedBy: "::").last ?? key
            let trimmed = bare.trimmingCharacters(in: .whitespaces)
            guard let first = trimmed.first else { return trimmed }
            return first.uppercased() + trimmed.dropFirst()
        }
        // Keys are "Category::Name" (same convention as PackingListViewModel's
        // itemState keys) - prefer the exact category-aware icon lookup over
        // the free-text substring fallback, since these are always real
        // ITEM_DB entries, not custom items.
        func icon(for key: String) -> String? {
            let parts = key.components(separatedBy: "::")
            if parts.count == 2, let category = PackingCategory(rawValue: parts[0]),
               let asset = PackingIcons.assetName(category: category, name: parts[1], gender: profile.gender ?? "") {
                return asset
            }
            return PackingIcons.assetNameForCustomItem(cleanName(key))
        }

        let sortedPacked = itemPacked.sorted { $0.value > $1.value }
        let sortedAll = itemCounts.sorted { $0.value > $1.value }
        var used = Set<String>()
        var insights: [AIInsight] = []

        let lang = LanguageManager.shared
        if let always = sortedPacked.first ?? sortedAll.first {
            used.insert(always.key)
            insights.append(AIInsight(iconAsset: icon(for: always.key), text: lang.tr("profile.aiInsights.alwaysPack", ["item": cleanName(always.key)])))
        }
        if let also = sortedPacked.first(where: { !used.contains($0.key) }) ?? sortedAll.first(where: { !used.contains($0.key) }) {
            used.insert(also.key)
            insights.append(AIInsight(iconAsset: icon(for: also.key), text: lang.tr("profile.aiInsights.alsoPack", ["item": cleanName(also.key)])))
        }
        if let most = sortedPacked.first(where: { !used.contains($0.key) }) ?? sortedAll.first(where: { !used.contains($0.key) }) {
            used.insert(most.key)
            insights.append(AIInsight(iconAsset: icon(for: most.key), text: lang.tr("profile.aiInsights.mostPacked", ["item": cleanName(most.key)])))
        }
        let destCounts = Dictionary(grouping: trips.map(\.destination).filter { !$0.isEmpty }, by: { $0 }).mapValues(\.count)
        if let favorite = destCounts.max(by: { $0.value < $1.value })?.key {
            insights.append(AIInsight(iconAsset: nil, text: lang.tr("profile.aiInsights.favoriteDestination", ["destination": favorite])))
        }
        aiInsights = insights
    }

    /// Next tier above the current one, or nil at the top tier — used by
    /// the Explorer Level progress bar.
    var nextTier: BadgeTier? {
        BadgeLevels.tiers.first { $0.min > badgeTier.min }
    }

    var levelProgress: Double {
        guard let nextTier else { return 1 }
        let span = Double(nextTier.min - badgeTier.min)
        guard span > 0 else { return 1 }
        return min(1, max(0, Double(totalItemsPacked - badgeTier.min) / span))
    }

    func save() async {
        guard let userId else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await profileRepository.save(userId: userId, profile: profile)
        } catch {
            errorMessage = "Couldn't save your changes. Please try again."
        }
    }

    func changePassword() async {
        guard let userEmail else { return }
        passwordChangeSucceeded = false
        guard !newPassword.isEmpty else {
            passwordChangeMessage = nil
            return
        }
        guard newPassword == confirmPassword else {
            passwordChangeMessage = "New passwords don't match."
            return
        }
        let outcome = await authService.changePassword(currentPassword: currentPassword, newPassword: newPassword, email: userEmail)
        switch outcome {
        case .success:
            passwordChangeSucceeded = true
            passwordChangeMessage = "Password updated."
            currentPassword = ""
            newPassword = ""
            confirmPassword = ""
        case .failure(let message):
            passwordChangeMessage = message
        case .needsEmailConfirmation:
            break
        }
    }

    /// Returns true on success — caller (the view) is responsible for
    /// signing out and navigating away, matching how AppState already
    /// owns all root-navigation decisions.
    func deleteAccount() async -> Bool {
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        let outcome = await authService.deleteAccount()
        if case .failure(let message) = outcome {
            errorMessage = message
        }
        return outcome == .success
    }

    /// Pure client-side bundle of the user's data for Export — no server
    /// call, matching Auth.exportData()'s equivalent.
    func exportDataFileURL() async -> URL? {
        guard let userId else { return nil }
        struct ExportBundle: Encodable {
            let profile: Profile
            let trips: [Trip]
        }
        let tripRepo = TripRepository()
        let trips = ((try? await tripRepo.fetchTrips()) ?? []).map(\.trip)
        let bundle = ExportBundle(profile: profile, trips: trips)
        guard let data = try? JSONEncoder().encode(bundle) else { return nil }

        /* This file is the whole account — profile and every trip — in
           plaintext. It used to be written with default protection, named
           after the user's uuid (which then travelled with the file to
           whoever it was AirDropped to), and left in tmp/ indefinitely for
           the OS to reclaim whenever it felt like it. Now: protected at
           rest, kept out of backups, neutrally named, and any previous
           export is removed before a new one is written. */
        let fm = FileManager.default
        let url = fm.temporaryDirectory.appendingPathComponent("Packmates-Data-Export.json")
        Self.removeStaleExports(in: fm.temporaryDirectory)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        } catch {
            return nil
        }
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(values)
        return url
    }

    /// Includes the old uuid-named files, so an export written by a
    /// previous build doesn't sit there forever.
    private static func removeStaleExports(in directory: URL) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: directory.path) else { return }
        for name in names where name.hasPrefix("packmates-export-") || name == "Packmates-Data-Export.json" {
            try? fm.removeItem(at: directory.appendingPathComponent(name))
        }
    }
}
