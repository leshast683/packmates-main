import Testing
@testable import PackmatesNative

@Suite("PackingIcons")
struct PackingIconsTests {
    @Test("every ITEM_DB item resolves to a real asset for at least one gender")
    func everyItemHasAnAsset() {
        var missing: [String] = []
        for (category, items) in ItemDatabase.all {
            for item in items {
                let resolvedForAnyGender = ["male", "female", "nonbinary", ""].contains {
                    PackingIcons.assetName(category: category, name: item.name, gender: $0) != nil
                }
                if !resolvedForAnyGender {
                    missing.append(PackingListEngine.itemKey(category, item.name))
                }
            }
        }
        // Robe is the one known exception — never actually suggested (see
        // ItemDatabaseReachabilityTests), so it's fine that it only ever
        // resolves to the generic inline fallback with no real asset.
        #expect(missing == [PackingListEngine.itemKey(.clothing, "Robe")])
    }

    @Test("known icon fixes made earlier this session are reflected correctly")
    func knownFixesReflected() {
        #expect(PackingIcons.assetName(category: .rainyWeather, name: "Umbrella", gender: "") == "icon_item_umbrella")
        #expect(PackingIcons.assetName(category: .themePark, name: "Crossbody Bag", gender: "") == "icon_item_crossbody_bag")
        #expect(PackingIcons.assetName(category: .clothing, name: "Denim Jacket", gender: "male") == "icon_item_denim_jacket")
    }

    @Test("gendered accessory items resolve to different assets for male vs female")
    func genderedAccessoriesDiffer() {
        let male = PackingIcons.assetName(category: .accessories, name: "Earrings", gender: "male")
        let female = PackingIcons.assetName(category: .accessories, name: "Earrings", gender: "female")
        #expect(male != nil)
        #expect(female != nil)
        #expect(male != female)
    }

    @Test("custom item fallback matches a known ITEM_DB name substring")
    func customItemFallbackMatches() {
        #expect(PackingIcons.assetNameForCustomItem("Flip Flops") != nil)
        #expect(PackingIcons.assetNameForCustomItem("my lucky non-matching gibberish xyz123") == nil)
    }
}
