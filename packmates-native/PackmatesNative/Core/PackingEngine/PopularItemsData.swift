import SwiftUI

/// Port of index.js's `POPULAR` dict, backing the Home dashboard's
/// "Others Also Packed" strip — purely illustrative/aggregate data (not
/// per-trip real packing stats), keyed by the exact activity-category
/// strings in `Trip.activityCategories` (see ItemDatabase's `Activity`
/// raw values).
struct PopularItem {
    let name: String
    let pct: Int
    let circleBg: Color
    let barColor: Color

    init(_ name: String, _ pct: Int, _ r: Double, _ g: Double, _ b: Double, _ a: Double, _ barHex: String) {
        self.name = name
        self.pct = pct
        self.circleBg = Color(red: r / 255, green: g / 255, blue: b / 255).opacity(a)
        self.barColor = Color(hex: barHex)
    }
}

enum PopularItemsData {
    static let popular: [String: [PopularItem]] = [
        "Beach": [
            PopularItem("Sunscreen", 90, 255, 200, 40, 0.15, "f5a623"),
            PopularItem("Beach Towel", 88, 30, 150, 220, 0.14, "29b6f6"),
            PopularItem("Sunglasses", 85, 255, 200, 40, 0.12, "f5a623"),
            PopularItem("Flip Flops", 82, 30, 150, 220, 0.11, "29b6f6"),
            PopularItem("Snorkel Set", 72, 30, 200, 200, 0.12, "26c6da"),
        ],
        "Hiking": [
            PopularItem("Hiking Boots", 94, 95, 157, 48, 0.15, "7cc63e"),
            PopularItem("Water Bottle", 89, 95, 157, 48, 0.12, "7cc63e"),
            PopularItem("Backpack", 87, 95, 157, 48, 0.10, "7cc63e"),
            PopularItem("Insect Repellent", 75, 78, 180, 130, 0.12, "4ecece"),
            PopularItem("Snacks", 72, 220, 150, 50, 0.12, "f5a623"),
        ],
        "Camping": [
            PopularItem("Tent", 95, 52, 140, 80, 0.15, "4caf50"),
            PopularItem("Sleeping Bag", 93, 52, 140, 80, 0.13, "4caf50"),
            PopularItem("Camp Stove", 80, 52, 140, 80, 0.10, "4caf50"),
            PopularItem("Insect Repellent", 77, 78, 180, 130, 0.11, "4ecece"),
            PopularItem("Firestarter", 70, 52, 140, 80, 0.09, "4caf50"),
        ],
        "Road Trip": [
            PopularItem("Snacks", 91, 220, 150, 50, 0.15, "f5a623"),
            PopularItem("Car Charger", 88, 220, 150, 50, 0.13, "f5a623"),
            PopularItem("Travel Pillow", 82, 220, 150, 50, 0.10, "f5a623"),
            PopularItem("Sunglasses", 79, 255, 200, 40, 0.11, "f5a623"),
            PopularItem("Water Bottle", 76, 95, 157, 48, 0.10, "7cc63e"),
        ],
        "Snow Sports": [
            PopularItem("Ski Jacket", 94, 100, 160, 220, 0.15, "42a5f5"),
            PopularItem("Gloves", 91, 100, 160, 220, 0.13, "42a5f5"),
            PopularItem("Thermal Base Layer", 88, 100, 160, 220, 0.11, "42a5f5"),
            PopularItem("Ski Goggles", 85, 100, 160, 220, 0.09, "42a5f5"),
            PopularItem("Wool Socks", 80, 95, 157, 48, 0.12, "7cc63e"),
        ],
        "Business Trip": [
            PopularItem("Laptop", 96, 100, 100, 200, 0.15, "7986cb"),
            PopularItem("Business Cards", 85, 100, 100, 200, 0.12, "7986cb"),
            PopularItem("Dress Shirts", 84, 100, 100, 200, 0.10, "7986cb"),
            PopularItem("Blazer", 81, 100, 100, 200, 0.09, "7986cb"),
            PopularItem("Notebook", 76, 100, 100, 200, 0.08, "7986cb"),
        ],
        "City Sightseeing": [
            PopularItem("Camera", 89, 78, 206, 206, 0.15, "4ecece"),
            PopularItem("Sneakers", 87, 78, 206, 206, 0.12, "4ecece"),
            PopularItem("Backpack", 84, 95, 157, 48, 0.11, "7cc63e"),
            PopularItem("Water Bottle", 78, 95, 157, 48, 0.09, "7cc63e"),
            PopularItem("Travel Guidebook", 70, 78, 206, 206, 0.09, "4ecece"),
        ],
        "Swimming": [
            PopularItem("Goggles", 92, 30, 200, 200, 0.15, "26c6da"),
            PopularItem("Swim Cap", 82, 30, 200, 200, 0.12, "26c6da"),
            PopularItem("Aqua Shoes", 75, 30, 200, 200, 0.10, "26c6da"),
            PopularItem("Sunscreen", 85, 255, 200, 40, 0.12, "f5a623"),
            PopularItem("Flip Flops", 78, 30, 150, 220, 0.11, "29b6f6"),
        ],
        "Gym": [
            PopularItem("Workout Clothes", 91, 255, 130, 50, 0.15, "ff7043"),
            PopularItem("Sports Shoes", 88, 255, 130, 50, 0.13, "ff7043"),
            PopularItem("Gym Towel", 82, 255, 130, 50, 0.11, "ff7043"),
            PopularItem("Water Bottle", 79, 255, 130, 50, 0.09, "ff7043"),
            PopularItem("Running Shoes", 74, 255, 130, 50, 0.08, "ff7043"),
        ],
        "Night Out": [
            PopularItem("Blazer", 88, 12, 122, 122, 0.15, "0c7a7a"),
            PopularItem("Dress Shoes", 84, 12, 122, 122, 0.12, "0c7a7a"),
            PopularItem("Perfume/Cologne", 80, 12, 122, 122, 0.10, "0c7a7a"),
            PopularItem("Watch", 75, 95, 157, 48, 0.12, "7cc63e"),
            PopularItem("Jumpsuit", 70, 12, 122, 122, 0.09, "0c7a7a"),
        ],
        "Festival": [
            PopularItem("Tent", 89, 95, 157, 48, 0.15, "5f9d30"),
            PopularItem("Sleeping Bag", 86, 95, 157, 48, 0.13, "5f9d30"),
            PopularItem("Sunglasses", 83, 12, 122, 122, 0.12, "0c7a7a"),
            PopularItem("Water Bottle", 80, 95, 157, 48, 0.10, "7cc63e"),
            PopularItem("Fanny Pack", 76, 12, 122, 122, 0.10, "0c7a7a"),
        ],
        "Cruise": [
            PopularItem("Matching Set", 90, 30, 100, 200, 0.15, "42a5f5"),
            PopularItem("Motion Sickness Medication", 85, 30, 100, 200, 0.12, "42a5f5"),
            PopularItem("Panama Hat", 82, 30, 100, 200, 0.10, "42a5f5"),
            PopularItem("Waterproof Sandals", 79, 30, 100, 200, 0.09, "42a5f5"),
            PopularItem("Floral Top", 74, 30, 100, 200, 0.08, "42a5f5"),
        ],
        "Dining": [
            PopularItem("Blazer", 87, 180, 80, 80, 0.15, "ef5350"),
            PopularItem("Dress Shoes", 83, 180, 80, 80, 0.12, "ef5350"),
            PopularItem("Button-Down Shirts", 79, 180, 80, 80, 0.10, "ef5350"),
            PopularItem("Dress Pants", 74, 180, 80, 80, 0.09, "ef5350"),
            PopularItem("Tie", 70, 180, 80, 80, 0.08, "ef5350"),
        ],
        "Theme Park": [
            PopularItem("Sneakers", 93, 220, 100, 50, 0.15, "ff7043"),
            PopularItem("Water Bottle", 89, 220, 100, 50, 0.12, "ff7043"),
            PopularItem("Sunglasses", 85, 220, 100, 50, 0.10, "ff7043"),
            PopularItem("Power Bank", 78, 100, 100, 200, 0.10, "7986cb"),
            PopularItem("Camera", 74, 78, 206, 206, 0.10, "4ecece"),
        ],
        "Baby": [
            PopularItem("Diapers", 97, 78, 206, 206, 0.15, "4ecece"),
            PopularItem("Baby Wipes", 95, 78, 206, 206, 0.13, "4ecece"),
            PopularItem("Baby Bottle", 90, 95, 157, 48, 0.13, "7cc63e"),
            PopularItem("Baby Clothes", 87, 78, 206, 206, 0.11, "4ecece"),
            PopularItem("Stroller", 82, 95, 157, 48, 0.10, "7cc63e"),
        ],
        "_default": [
            PopularItem("Passport", 97, 78, 206, 206, 0.15, "4ecece"),
            PopularItem("Charger", 95, 100, 100, 200, 0.14, "7986cb"),
            PopularItem("Power Bank", 90, 100, 100, 200, 0.12, "7986cb"),
            PopularItem("Sneakers", 85, 78, 206, 206, 0.11, "4ecece"),
            PopularItem("Headphones", 80, 100, 100, 200, 0.10, "7986cb"),
        ],
    ]

    /// Port of index.js's dedup-by-name walk over the user's trip
    /// activities, falling back to `_default`, then capped to 5 — the
    /// exact shape the "Others Also Packed" strip renders.
    static func shownItems(for activityCategories: [String]) -> [PopularItem] {
        let activities = activityCategories.isEmpty ? ["_default"] : activityCategories
        var seen = Set<String>()
        var items: [PopularItem] = []
        for activity in activities {
            for item in popular[activity] ?? popular["_default"]! {
                guard !seen.contains(item.name) else { continue }
                seen.insert(item.name)
                items.append(item)
            }
        }
        return Array(items.prefix(5))
    }
}
