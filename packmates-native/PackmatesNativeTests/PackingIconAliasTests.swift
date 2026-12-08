import Testing
@testable import PackmatesNative

/// The icons on a shared trip's packing chips come from
/// `assetNameForCustomItem`, which has no catalogue entry to look these
/// names up by — so each mapping is a deliberate choice, and a silent
/// regression here just shows a plain bag glyph rather than failing.
@Suite("Packing icon aliases")
struct PackingIconAliasTests {

    @Test("aliased names resolve to the intended artwork")
    func aliasesResolve() {
        let expected: [String: String] = [
            "Motion Sickness Pills": "motion_sickness_med",
            "Evening Top": "blouse",
            "Casual Button-Down Shirt": "button_down",
            "Light Cover-Up": "denim_jacket",
            "Espadrilles": "espadrilles",
            "Boat Shoes": "aqua_shoes",
            "Swimsuit": "swimsuit",
            "Hairbrush": "hair_brush",
            "Memory Cards": "usb_drive",
            "Cotton Swabs": "qtips",
            "Electrolyte Tablets": "electrolyte_packets",
            "Travel Journal and Pen": "travel_guidebook",
            "Thermal Base Layer": "thermal_base_layer",
            "Swimwear": "swimming_trunks",
            "Pain Relievers": "pain_relievers",
            "Boarding Passes": "boarding_pass",
            "Printed Boarding Pass": "boarding_pass",
            "Laundry Bag": "laundry_bag",
            "Travel Games": "travel_games",
            "Ziplock Bags": "ziplock_bags",
            "Headlamp": "headlamp",
            "Blister Plasters": "blister_bandages",
            "Sunburn Relief Spray": "sunburn_relief",
            "After-Sun Lotion": "sunburn_relief",
            "Compass": "compass",
            "Casual Evening Outfit": "evening_outfit",
            "Gaiters": "gaiters",
            "Reusable Utensils": "reusable_utensils",
            "Trail Runners": "trail_runners",
            "Beach Mat": "beach_mat",
            "Mini Sewing Kit": "sewing_kit",
            "Sewing Kit": "sewing_kit",
        ]
        for (itemName, iconKey) in expected {
            let wanted = PackingIconNames.byIconKey[iconKey]
            #expect(wanted != nil, "icon key \(iconKey) is missing from byIconKey")
            #expect(PackingIconNames.byIconKey[iconKey] == PackingIcons.assetNameForCustomItem(itemName),
                    "\(itemName) should use the \(iconKey) artwork")
        }
    }

    @Test("aliases are case- and whitespace-insensitive")
    func aliasesNormalize() {
        #expect(PackingIcons.assetNameForCustomItem("  BOAT SHOES ")
                == PackingIcons.assetNameForCustomItem("Boat Shoes"))
    }

    @Test("the substring fallback is stable across calls")
    func fallbackIsDeterministic() {
        // It used to return whatever the dictionary yielded first, so the
        // same item could draw a different icon between launches.
        for name in ["Antacids", "Hairbrush", "Boarding Passes", "Sunburn Relief Spray"] {
            let first = PackingIcons.assetNameForCustomItem(name)
            for _ in 0..<50 {
                #expect(PackingIcons.assetNameForCustomItem(name) == first, "\(name) resolved inconsistently")
            }
        }
    }

    @Test("an unknown item resolves to nothing rather than a wrong icon")
    func unknownIsNil() {
        #expect(PackingIcons.assetNameForCustomItem("qzxwv nonsense") == nil)
        #expect(PackingIcons.assetNameForCustomItem("   ") == nil)
    }
}
