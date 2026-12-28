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

    @Test("Essentials/Electronics can be deleted like any other category")
    func alwaysSuggestCategoriesHonorDismissal() {
        // Previously these two ignored `dismissed` entirely, so the ✕ on a
        // Passport or a Laptop recorded the deletion and then re-suggested
        // the item regardless — a button that silently did nothing.
        let profile = Self.hawaiiProfile()
        let dismissed: Set<String> = [
            PackingListEngine.itemKey(.essentials, "ID"),
            PackingListEngine.itemKey(.electronics, "Laptop"),
        ]
        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: dismissed)
        #expect(!keys.contains(PackingListEngine.itemKey(.essentials, "ID")))
        #expect(!keys.contains(PackingListEngine.itemKey(.electronics, "Laptop")))
        // ...and nothing else in those categories is affected.
        #expect(keys.contains(PackingListEngine.itemKey(.essentials, "Cash")))
        #expect(keys.contains(PackingListEngine.itemKey(.electronics, "Camera")))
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

    @Test("nonbinary and unset get the union of both gendered lists")
    func nonBinaryGetsBothGenderedLists() {
        // The rule is: male sees unisex + male, female sees unisex + female,
        // and anyone who isn't one of those two sees everything. It can't be
        // left to the ~300 individual suggest rules — most male items are
        // written `g != "female"`, which nonbinary already passes, but
        // Accessories::Chain is gated on an exclusive `g == "male"`, so
        // nonbinary used to lose exactly that one item while getting every
        // other male one.
        var profile = TripProfile()
        profile.business = true
        profile.nightOut = true

        let male = Set(PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: []))
        let female = Set(PackingListEngine.suggestedItemKeys(profile: profile, userGender: "female", dismissed: []))
        let union = male.union(female)

        for gender: Gender in ["nonbinary", "", PackingListEngine.sharedListGender] {
            let keys = Set(PackingListEngine.suggestedItemKeys(profile: profile, userGender: gender, dismissed: []))
            #expect(keys == union, "gender \(gender) should see every gendered item")
        }

        // The one item that exposed the gap.
        let chain = PackingListEngine.itemKey(.accessories, "Chain")
        #expect(male.contains(chain))
        #expect(!female.contains(chain))
        for gender: Gender in ["nonbinary", "", PackingListEngine.sharedListGender] {
            #expect(PackingListEngine.suggestedItemKeys(profile: profile, userGender: gender, dismissed: []).contains(chain))
        }

        // And a binary gender still never picks up the other's items.
        #expect(!male.contains(PackingListEngine.itemKey(.nightOut, "Heels")))
        #expect(!female.contains(PackingListEngine.itemKey(.businessTrip, "Tie")))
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

    @Test("every category is deletable, including Essentials and Electronics")
    func dismissalHonoredForAllCategories() {
        // These two were exempt from `dismissed`, so tapping ✕ on a Passport
        // or a Laptop recorded the dismissal and re-suggested the item
        // anyway — a delete button that silently did nothing.
        let profile = Self.hawaiiProfile()
        let cases: [(PackingCategory, String)] = [
            (.essentials, "Passport"),
            (.electronics, "Laptop"),
            (.toiletries, "Razor"),
            (.clothing, "Socks"),
        ]
        for (category, name) in cases {
            let key = PackingListEngine.itemKey(category, name)
            let before = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: [])
            guard before.contains(key) else { continue }   // not suggested on this fixture
            let after = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: [key])
            #expect(!after.contains(key), "\(key) survived being deleted")
        }
    }

    @Test("deleting one item doesn't remove any other")
    func dismissalIsScoped() {
        let profile = Self.hawaiiProfile()
        // Cash, not Passport: Hawaii is domestic, so isInternational is
        // false and Passport is never suggested on this fixture — deleting
        // it would be a no-op and the test would prove nothing.
        let key = PackingListEngine.itemKey(.essentials, "Cash")
        let before = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: [])
        let after = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "male", dismissed: [key])
        #expect(after.count == before.count - 1)
        #expect(Set(before).subtracting(after) == [key])
    }
}

/// The arithmetic behind every "X of Y packed" on every screen.
///
/// `itemState` is not a subset of the suggested list. It keeps whatever
/// the user has touched, which includes items off the AI shelf (left out
/// of the total on purpose) and items a trip edit stopped suggesting.
/// Counting Y over the suggested keys while counting X over all of
/// `itemState` mixes two different sets, and the dashboard ring, the
/// Profile row and the packing list each used to pick their own.
@Suite("Packed-count arithmetic")
struct PackedCountArithmeticTests {
    private func hawaii() -> TripProfile { PackingListEngineTests.hawaiiProfile() }

    @Test("counting every packed entry can report more packed than exist to pack")
    func countingAllEntriesOverruns() {
        let profile = hawaii()
        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: [])

        // Everything suggested is packed, plus three things that are not
        // suggested at all — an AI shelf item and two from a category this
        // trip doesn't call for.
        var itemState: [String: ItemState] = [:]
        for key in keys { itemState[key] = ItemState(packed: true, qty: 1) }
        for stray in ["AI::Type-G Adapter",
                      PackingListEngine.itemKey(.snowyWeather, "Snow Boots"),
                      PackingListEngine.itemKey(.snowSports, "Ski Goggles")] {
            #expect(!keys.contains(stray), "fixture assumes \(stray) isn't suggested for Hawaii in July")
            itemState[stray] = ItemState(packed: true, qty: 1)
        }

        let countingEveryEntry = itemState.values.filter(\.packed).count
        let countingSuggested = keys.filter { itemState[$0]?.packed == true }.count

        #expect(countingEveryEntry == keys.count + 3)
        #expect(countingEveryEntry > keys.count)   // "92 of 89"
        #expect(countingSuggested == keys.count)   // the honest answer
    }

    @Test("packed never exceeds total when both are counted over the suggested keys")
    func countingSuggestedCannotOverrun() {
        let profile = hawaii()
        let keys = PackingListEngine.suggestedItemKeys(profile: profile, userGender: "", dismissed: [])
        var itemState: [String: ItemState] = ["AI::Packing Cubes": ItemState(packed: true, qty: 1)]
        for key in keys.prefix(5) { itemState[key] = ItemState(packed: true, qty: 1) }

        let packed = keys.filter { itemState[$0]?.packed == true }.count
        #expect(packed == 5)
        #expect(packed <= keys.count)
    }
}
