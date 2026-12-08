import Testing
@testable import PackmatesNative

/// Guards against the exact bug class already hit (and fixed) twice in the
/// web app's suggestion engine: an item whose suggest() predicate becomes
/// permanently unreachable (e.g. after an edit) without anyone noticing,
/// because it was only ever tested against a single synthetic profile.
///
/// Per the approved plan, any "could this item ever be suggested" check
/// must probe BOTH an all-true and an all-false synthetic profile and OR
/// the results — a single all-true probe misses AND-of-negation predicates
/// like Jeans (`!hot && !beach`), which is true only when hot AND beach are
/// both false, i.e. never true against an all-true profile.
@Suite("ItemDatabase reachability")
struct ItemDatabaseReachabilityTests {
    /// Robe is the one item intentionally never suggested (`suggest: { _, _ in false }`)
    /// — a deliberate placeholder, not a bug.
    static let knownUnreachable: Set<String> = [
        PackingListEngine.itemKey(.clothing, "Robe")
    ]

    static let allTrueProfile = TripProfile(
        hot: true, cold: true, freezing: true, bitterCold: true, snowy: true, rainy: true, windy: true,
        beach: true, ski: true, hiking: true, camping: true, swimming: true,
        gym: true, business: true, nightOut: true, baby: true,
        themePark: true, festival: true, roadTrip: true, citySightseeing: true,
        dining: true, cruise: true, isInternational: true, springAllergy: true, sarongDest: true
    )
    static let allFalseProfile = TripProfile()
    static let genders: [Gender] = ["male", "female", "nonbinary"]

    /// Each flag true on its own, so a mixed condition like Coat's
    /// `cold && !freezing` is reachable: all-true fails its `!freezing`
    /// half and all-false fails its `cold` half, so the two extremes alone
    /// report such an item as permanently unsuggestable. The web app uses
    /// the same probe to decide what to RENDER, so a false negative there
    /// hides the item on exactly the trips it belongs on.
    static let singleFlagProfiles: [TripProfile] = {
        var out: [TripProfile] = []
        let setters: [(inout TripProfile) -> Void] = [
            { $0.hot = true }, { $0.cold = true }, { $0.freezing = true; $0.cold = true },
            // bitterCold implies the two tiers above it, exactly as
            // TripProfileBuilder derives them.
            { $0.bitterCold = true; $0.freezing = true; $0.cold = true },
            { $0.snowy = true; $0.freezing = true; $0.cold = true },
            { $0.rainy = true }, { $0.windy = true },
            { $0.beach = true; $0.hot = true; $0.swimming = true },
            { $0.ski = true; $0.cold = true }, { $0.hiking = true }, { $0.camping = true },
            { $0.swimming = true }, { $0.gym = true }, { $0.business = true },
            { $0.nightOut = true }, { $0.baby = true }, { $0.themePark = true },
            { $0.festival = true }, { $0.roadTrip = true }, { $0.citySightseeing = true },
            { $0.dining = true }, { $0.cruise = true }, { $0.isInternational = true },
            { $0.springAllergy = true }, { $0.sarongDest = true },
        ]
        for apply in setters {
            var p = TripProfile()
            apply(&p)
            out.append(p)
        }
        return out
    }()

    static func couldEverBeSuggested(_ item: PackingItem) -> Bool {
        genders.contains { gender in
            item.suggest(allTrueProfile, gender)
                || item.suggest(allFalseProfile, gender)
                || singleFlagProfiles.contains { item.suggest($0, gender) }
        }
    }

    @Test("every ITEM_DB item is reachable under some combination of profile flags and gender, except the known-intentional exception")
    func allItemsReachable() {
        var unreachable: [String] = []
        for (category, items) in ItemDatabase.all {
            for item in items {
                let key = PackingListEngine.itemKey(category, item.name)
                if Self.knownUnreachable.contains(key) { continue }
                if !Self.couldEverBeSuggested(item) {
                    unreachable.append(key)
                }
            }
        }
        #expect(unreachable.isEmpty, "Unreachable items found: \(unreachable)")
    }

    @Test("the known-intentional exception (Robe) is genuinely never suggested")
    func robeIsIntentionallyUnreachable() {
        let robe = ItemDatabase.all.first { $0.category == .clothing }!.items.first { $0.name == "Robe" }!
        #expect(Self.couldEverBeSuggested(robe) == false)
    }

    @Test("ITEM_DB has no duplicate category entries and every category is non-empty")
    func structuralSanity() {
        let categories = ItemDatabase.all.map(\.category)
        #expect(Set(categories).count == categories.count)
        for (category, items) in ItemDatabase.all {
            #expect(!items.isEmpty, "\(category.rawValue) has no items")
        }
    }
}
