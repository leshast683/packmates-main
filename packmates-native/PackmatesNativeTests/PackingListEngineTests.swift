import Testing
@testable import PackmatesNative

@Suite("PackingListEngine")
struct PackingListEngineTests {
    /// Hawaii, July, international trip with no activity chips — hot+beach
    /// true, cold/snowy/ski/business/etc. false. A broad but simple fixture
    /// used across several assertions below.
    static func hawaiiProfile() -> TripProfile {
        TripProfileBuilder.build(TripProfileInput(
            destination: "Hawaii", fromDate: "2026-07-10", destinationCountry: "United States", activityCategories: [], id: nil
        ))
    }

    @Test("Essentials/Electronics are suggested even when dismissed")
    func alwaysSuggestCategoriesIgnoreDismissal() {
        let profile = Self.hawaiiProfile()
        let dismissed: Set<String> = [
            PackingListEngine.itemKey(.essentials, "ID"),
            PackingListEngine.itemKey(.electronics, "Laptop"),
        ]
        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: dismissed)
        #expect(keys.contains(PackingListEngine.itemKey(.essentials, "ID")))
        #expect(keys.contains(PackingListEngine.itemKey(.electronics, "Laptop")))
    }

    @Test("dismissing an item in a non-always-suggest category hides it")
    func dismissalHidesNonEssentialItems() {
        let profile = Self.hawaiiProfile()
        let key = PackingListEngine.itemKey(.beach, "Beach Towel")
        let withoutDismissal = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: [])
        let withDismissal = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: [key])
        #expect(withoutDismissal.contains(key))
        #expect(!withDismissal.contains(key))
    }

    @Test("custom items are always included regardless of suggest()")
    func customItemsAlwaysIncluded() {
        let profile = Self.hawaiiProfile()
        let keys = PackingListEngine.suggestedItemKeys(
            profile: profile, userGender: "", dismissed: [],
            customItems: ["Clothing": ["Lucky Socks"]]
        )
        #expect(keys.contains(PackingListEngine.itemKey(.clothing, "Lucky Socks")))
    }

    @Test("an item suggested by multiple categories appears only once, under its FIRST category in ITEM_DB order")
    func dedupeAcrossCategoriesKeepsFirstOccurrence() {
        // "Sunglasses" is suggested by Beach, Hot & Sunny Weather, Theme
        // Park, Road Trip, and City Sightseeing — Beach comes first in
        // ITEM_DB, so that's the key that must win.
        var profile = Self.hawaiiProfile()
        profile.themePark = true
        profile.roadTrip = true
        profile.citySightseeing = true

        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: [])
        let sunglassesKeys = keys.filter { $0.hasSuffix("::Sunglasses") }
        #expect(sunglassesKeys == [PackingListEngine.itemKey(.beach, "Sunglasses")])
    }

    @Test("gender-restricted items only appear for the matching gender")
    func genderRestrictedItems() {
        var profile = TripProfile()
        profile.business = true

        let maleKeys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: [])
        let femaleKeys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "female", dismissed: [])

        #expect(maleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Tie")))
        #expect(maleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Suit")))
        #expect(!maleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Pencil Skirt")))

        #expect(!femaleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Tie")))
        #expect(!femaleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Suit")))
        #expect(femaleKeys.contains(PackingListEngine.itemKey(.businessTrip, "Pencil Skirt")))
    }

    @Test("Jeans (an AND-of-negations predicate) is suggested for a cold non-beach trip")
    func andOfNegationsPredicateWorksDirectly() {
        // Jeans: suggest: p => !p.hot && !p.beach — a direct profile-based
        // check, not the "could this ever be suggested" reachability
        // question (see ItemDatabaseReachabilityTests for that).
        let coldProfile = TripProfileBuilder.build(TripProfileInput(
            destination: "Paris", fromDate: "2026-01-10", destinationCountry: "France", activityCategories: [], id: nil
        ))
        let hotProfile = TripProfileBuilder.build(TripProfileInput(
            destination: "Hawaii", fromDate: "2026-07-10", destinationCountry: "United States", activityCategories: [], id: nil
        ))
        let coldKeys = PackingListEngine.suggestedItemKeys(profile: coldProfile, userGender: "", dismissed: [])
        let hotKeys = PackingListEngine.suggestedItemKeys(profile: hotProfile, userGender: "", dismissed: [])

        #expect(coldKeys.contains(PackingListEngine.itemKey(.clothing, "Jeans")))
        #expect(!hotKeys.contains(PackingListEngine.itemKey(.clothing, "Jeans")))
    }
}
