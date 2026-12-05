import Foundation

/// Literal, item-for-item port of lib/packing-items.js's `ITEM_DB`.
/// Category and item ORDER matters (PackingListEngine dedupes by first
/// occurrence across categories in this order) — do not reorder or
/// alphabetize when editing.
struct PackingItem: Sendable {
    let name: String
    /// Communal group gear (a first aid kit, a tripod, baby gear, etc.) -
    /// the opposite of the per-traveler default every other item gets.
    /// Defaulted on the parameter (not the property) - an inline default
    /// on the property itself drops out of Swift's synthesized
    /// memberwise init entirely rather than becoming optional, the same
    /// gotcha TripProfileInput.weatherTags hit earlier.
    let shared: Bool
    /// How this item's default quantity scales with trip length, mirroring
    /// lib/packing-items.js's `per` field: `.day` is worn once a day,
    /// `.few` is re-worn every few days, `.trip` is one per traveler.
    let per: QtyScale
    let suggest: @Sendable (TripProfile, Gender) -> Bool

    enum QtyScale: Sendable { case trip, few, day }

    init(name: String, shared: Bool = false, per: QtyScale = .trip, suggest: @escaping @Sendable (TripProfile, Gender) -> Bool) {
        self.name = name
        self.shared = shared
        self.per = per
        self.suggest = suggest
    }
}

/// String raw values match the JS category keys exactly — they're used as
/// the `"Category::Name"` item key format (see PackingListEngine) and must
/// stay byte-identical with the web app's Supabase `packing_state` rows.
enum PackingCategory: String, CaseIterable {
    case essentials = "Essentials"
    case toiletries = "Toiletries"
    case accessories = "Accessories"
    case clothing = "Clothing"
    case shoes = "Shoes"
    case electronics = "Electronics"
    case businessTrip = "Business Trip"
    case gym = "Gym"
    case beach = "Beach"
    case swimming = "Swimming"
    case snowSports = "Snow Sports"
    case hiking = "Hiking"
    case camping = "Camping"
    case rainyWeather = "Rainy Weather"
    case hotSunnyWeather = "Hot & Sunny Weather"
    case snowyWeather = "Snowy Weather"
    case windyWeather = "Windy Weather"
    case coldWeather = "Cold Weather"
    case nightOut = "Night Out"
    case baby = "Baby"
    case themePark = "Theme Park"
    case festival = "Festival"
    case roadTrip = "Road Trip"
    case citySightseeing = "City Sightseeing"
    case dining = "Dining"
    case cruise = "Cruise"

    /// Not a catalogue category: the bucket AI-added, destination-specific
    /// items are grouped under for display. Raw value matches web's
    /// AI_HINT_CATEGORY so both clients key the same stored hints. It has no
    /// ItemDatabase.all entry and never appears in suggestedItemKeys —
    /// PackingListViewModel appends its items explicitly.
    case aiSuggested = "__ai__"

    /// Categories a user may file a custom item under. `allCases` would offer
    /// the AI sentinel in the picker, which isn't somewhere anyone should be
    /// able to put their own item.
    static var userSelectable: [PackingCategory] { allCases.filter { $0 != .aiSuggested } }

    var translationKey: String {
        switch self {
        case .essentials: "pack.category.essentials"
        case .toiletries: "pack.category.toiletries"
        case .accessories: "pack.category.accessories"
        case .clothing: "pack.category.clothing"
        case .shoes: "pack.category.shoes"
        case .electronics: "pack.category.electronics"
        case .businessTrip: "pack.category.businessTrip"
        case .gym: "pack.category.gym"
        case .beach: "pack.category.beach"
        case .swimming: "pack.category.swimming"
        case .snowSports: "pack.category.snowSports"
        case .hiking: "pack.category.hiking"
        case .camping: "pack.category.camping"
        case .rainyWeather: "pack.category.rainyWeather"
        case .hotSunnyWeather: "pack.category.hotSunnyWeather"
        case .snowyWeather: "pack.category.snowyWeather"
        case .windyWeather: "pack.category.windyWeather"
        case .coldWeather: "pack.category.coldWeather"
        case .nightOut: "pack.category.nightOut"
        case .baby: "pack.category.baby"
        case .themePark: "pack.category.themePark"
        case .festival: "pack.category.festival"
        case .roadTrip: "pack.category.roadTrip"
        case .citySightseeing: "pack.category.citySightseeing"
        case .dining: "pack.category.dining"
        case .cruise: "pack.category.cruise"
        // Rendered with the destination interpolated ("For Lisbon"), so the
        // view passes a variable rather than using this key bare.
        case .aiSuggested: "pack.ai.sectionTitle"
        }
    }
}

enum ItemDatabase {
    /// Ordered exactly as ITEM_DB's `Object.entries` iteration order (JS
    /// object key insertion order == source order here).
    static let all: [(category: PackingCategory, items: [PackingItem])] = [
        (.essentials, [
            PackingItem(name: "Passport", suggest: { p, _ in p.isInternational }),
            PackingItem(name: "ID", suggest: { _, _ in true }),
            PackingItem(name: "Cash", suggest: { _, _ in true }),
            PackingItem(name: "Credit Card", suggest: { _, _ in true }),
            PackingItem(name: "Phone", suggest: { _, _ in true }),
            PackingItem(name: "Charger", suggest: { _, _ in true }),
            PackingItem(name: "Headphones", suggest: { _, _ in true }),
            PackingItem(name: "Power Bank", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Keys", suggest: { _, _ in true }),
            PackingItem(name: "Sleep Mask", suggest: { _, _ in true }),
            PackingItem(name: "Neck Pillow", suggest: { _, _ in true }),
            PackingItem(name: "Hand Sanitizer", suggest: { _, _ in true }),
            PackingItem(name: "Prescription Medication", suggest: { _, _ in true }),
            PackingItem(name: "Vitamins", suggest: { _, _ in true }),
            PackingItem(name: "Book", suggest: { _, _ in true }),
            PackingItem(name: "Prescription Glasses", suggest: { _, _ in true }),
            PackingItem(name: "Allergy Medication", suggest: { p, _ in p.springAllergy }),
        ]),
        (.toiletries, [
            PackingItem(name: "Toothbrush", suggest: { _, _ in true }),
            PackingItem(name: "Toothpaste", suggest: { _, _ in true }),
            PackingItem(name: "Shampoo", suggest: { _, _ in true }),
            PackingItem(name: "Conditioner", suggest: { _, _ in true }),
            PackingItem(name: "Body Wash", suggest: { _, _ in true }),
            PackingItem(name: "Deodorant", suggest: { _, _ in true }),
            PackingItem(name: "Razor", suggest: { _, _ in true }),
            PackingItem(name: "Nail Clippers", suggest: { _, _ in true }),
            PackingItem(name: "Face Mask", suggest: { _, _ in true }),
            PackingItem(name: "Eye Patches", suggest: { _, _ in true }),
            PackingItem(name: "Contact Lenses", suggest: { _, _ in true }),
            PackingItem(name: "Moisturizer", suggest: { _, _ in true }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.hot || p.beach || p.hiking || p.camping }),
            PackingItem(name: "Lip Balm", suggest: { p, _ in p.cold || p.snowy || p.windy || p.ski }),
            PackingItem(name: "Hair Brush", suggest: { _, _ in true }),
            PackingItem(name: "Hairspray", suggest: { _, _ in true }),
            PackingItem(name: "Hair Styling Products", suggest: { _, g in g == "male" }),
            PackingItem(name: "Comb", suggest: { _, _ in true }),
            PackingItem(name: "Mouthwash", suggest: { _, _ in true }),
            PackingItem(name: "Makeup Remover", suggest: { _, g in g != "male" }),
            PackingItem(name: "Makeup Wipes", suggest: { _, g in g != "male" }),
            PackingItem(name: "Antibacterial Wipes", suggest: { _, _ in true }),
            PackingItem(name: "Q-Tips", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Floss", suggest: { _, _ in true }),
            PackingItem(name: "Hand Cream", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Moisturizing Mist", suggest: { _, g in g != "male" }),
            PackingItem(name: "Perfume/Cologne", suggest: { _, _ in true }),
            PackingItem(name: "Makeup", suggest: { _, g in g != "male" }),
            PackingItem(name: "Feminine Hygiene Products", suggest: { _, g in g != "male" }),
            PackingItem(name: "Shaving Cream", suggest: { _, g in g != "female" }),
            PackingItem(name: "Hair Gel", suggest: { _, g in g != "female" }),
        ]),
        (.accessories, [
            // Earrings/Bracelet/Ring have both male and female icon art
            // (see PackingIcons), so they're shown to everyone. Chain is
            // strictly male-only; Necklace covers everyone else.
            PackingItem(name: "Earrings", suggest: { _, _ in true }),
            PackingItem(name: "Chain", suggest: { _, g in g == "male" }),
            PackingItem(name: "Necklace", suggest: { _, g in g != "male" }),
            PackingItem(name: "Bracelet", suggest: { _, _ in true }),
            PackingItem(name: "Ring", suggest: { _, _ in true }),
            PackingItem(name: "Glasses Case", suggest: { _, _ in true }),
        ]),
        (.clothing, [
            PackingItem(name: "Denim Jacket", suggest: { p, _ in p.citySightseeing || p.nightOut }),
            PackingItem(name: "T-Shirts", per: .day, suggest: { _, _ in true }),
            PackingItem(name: "Tank Tops", per: .day, suggest: { p, _ in p.hot || p.beach || p.gym }),
            PackingItem(name: "Long Sleeve Shirts", per: .day, suggest: { p, _ in !p.hot || p.hiking || p.camping }),
            PackingItem(name: "Button-Down Shirts", per: .day, suggest: { p, _ in p.business }),
            PackingItem(name: "Blouse", per: .day, suggest: { p, g in g != "male" && (p.business || p.hot) }),
            PackingItem(name: "Hoodie", suggest: { p, _ in !p.hot && !p.beach }),
            PackingItem(name: "Cardigan", suggest: { p, _ in !p.hot || p.business }),
            PackingItem(name: "Sweater", suggest: { p, _ in p.cold || p.snowy }),
            PackingItem(name: "Vest", suggest: { p, _ in p.cold || p.hiking }),
            PackingItem(name: "Jeans", per: .few, suggest: { p, _ in !p.hot && !p.beach }),
            PackingItem(name: "Pants", per: .few, suggest: { p, _ in !p.beach || p.business || p.hiking }),
            PackingItem(name: "Chinos", per: .few, suggest: { p, _ in p.business || (!p.hot && !p.beach) }),
            PackingItem(name: "Sweatpants", per: .few, suggest: { p, _ in p.gym || p.camping }),
            PackingItem(name: "Leggings", per: .few, suggest: { p, _ in p.gym || p.hiking || p.cold }),
            PackingItem(name: "Shorts", per: .few, suggest: { p, _ in p.hot || p.beach || p.gym }),
            PackingItem(name: "Skirt", per: .few, suggest: { p, g in g != "male" && (p.hot || p.beach || (p.business && !p.cold)) }),
            PackingItem(name: "Dress", suggest: { p, g in g != "male" && (p.hot || p.beach || (p.business && !p.cold)) }),
            PackingItem(name: "Sarong", suggest: { p, g in g != "male" && p.sarongDest }),
            PackingItem(name: "Rain Jacket", suggest: { p, _ in p.rainy || p.hiking || p.camping }),
            PackingItem(name: "Coat", suggest: { p, _ in p.cold || p.snowy }),
            PackingItem(name: "Underwear", per: .day, suggest: { _, _ in true }),
            PackingItem(name: "Sports Bra", per: .day, suggest: { p, g in g != "male" && (p.gym || p.beach || p.hiking || p.swimming) }),
            PackingItem(name: "Socks", per: .day, suggest: { _, _ in true }),
            PackingItem(name: "Thermal Underwear", suggest: { p, _ in p.cold || p.snowy || p.ski }),
            PackingItem(name: "Pajamas", per: .few, suggest: { _, _ in true }),
            PackingItem(name: "Scarf", suggest: { p, _ in p.cold || p.snowy }),
            PackingItem(name: "Gloves", suggest: { p, _ in p.ski }),
            PackingItem(name: "Beanie", suggest: { p, _ in p.cold || p.snowy || p.ski }),
            PackingItem(name: "Wool Socks", per: .day, suggest: { p, _ in p.cold || p.snowy || p.ski || p.hiking }),
            PackingItem(name: "Leather Jacket", suggest: { p, _ in !p.beach && !p.gym && !p.hiking && !p.hot }),
            PackingItem(name: "Beret", suggest: { _, g in g != "male" }),
            PackingItem(name: "Bra", per: .day, suggest: { _, g in g != "male" }),
            PackingItem(name: "Tracksuit", suggest: { p, _ in p.gym || p.camping }),
            PackingItem(name: "Robe", suggest: { _, _ in false }),
            PackingItem(name: "Headband", suggest: { _, g in g != "male" }),
            PackingItem(name: "Purse", suggest: { _, g in g != "male" }),
            PackingItem(name: "Lingerie", suggest: { _, g in g != "male" }),
            PackingItem(name: "High-Waisted Jeans", suggest: { _, g in g != "male" }),
            PackingItem(name: "Belt", suggest: { _, _ in true }),
        ]),
        (.shoes, [
            PackingItem(name: "Sneakers", suggest: { _, _ in true }),
            PackingItem(name: "Running Shoes", suggest: { p, _ in p.gym || p.hiking }),
            PackingItem(name: "Sandals", suggest: { p, _ in p.hot || p.beach }),
            PackingItem(name: "Platform Sandals", suggest: { p, g in g != "male" && (p.hot || p.beach) }),
            PackingItem(name: "Flip Flops", suggest: { p, _ in p.beach || p.swimming }),
            PackingItem(name: "Pool Slides", suggest: { p, _ in p.swimming }),
            PackingItem(name: "Loafers", suggest: { p, _ in p.business || (!p.hiking && !p.beach && !p.cold) }),
            PackingItem(name: "Boots", suggest: { p, _ in p.cold || p.hiking }),
            PackingItem(name: "Platform Boots", suggest: { p, g in g != "male" && !p.beach }),
            PackingItem(name: "Heels", suggest: { p, g in g != "male" && !p.cold }),
            PackingItem(name: "Ballet Flats", suggest: { p, g in g != "male" && !p.hiking && !p.cold }),
            PackingItem(name: "Crocs", suggest: { p, _ in p.beach || p.camping }),
            PackingItem(name: "Tennis Shoes", suggest: { p, _ in p.gym }),
            PackingItem(name: "Walking Shoes", suggest: { p, _ in p.citySightseeing || p.themePark }),
            PackingItem(name: "Espadrilles", suggest: { p, _ in p.hot || p.beach }),
        ]),
        (.electronics, [
            PackingItem(name: "Laptop", suggest: { _, _ in true }),
            PackingItem(name: "Laptop Charger", suggest: { _, _ in true }),
            PackingItem(name: "Power Bank", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "USB Drive", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Camera", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Action Camera", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Tripod", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Hair Straightener", suggest: { _, g in g != "male" }),
            PackingItem(name: "Smart Watch", suggest: { _, _ in true }),
            PackingItem(name: "Drone", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Selfie Stick", shared: true, suggest: { _, _ in true }),
            PackingItem(name: "Hair Dryer", suggest: { _, _ in true }),
            PackingItem(name: "Travel Adapter", suggest: { p, _ in p.isInternational }),
            PackingItem(name: "E-Reader", shared: true, suggest: { _, _ in true }),
        ]),
        (.businessTrip, [
            PackingItem(name: "Dress Shirts", per: .day, suggest: { p, _ in p.business }),
            PackingItem(name: "Dress Pants", per: .few, suggest: { p, _ in p.business }),
            PackingItem(name: "Blazer", suggest: { p, _ in p.business }),
            PackingItem(name: "Suit", suggest: { p, g in g != "female" && p.business }),
            PackingItem(name: "Pencil Skirt", suggest: { p, g in g != "male" && p.business }),
            PackingItem(name: "Dress Shoes", suggest: { p, _ in p.business }),
            PackingItem(name: "Tie", suggest: { p, g in g != "female" && p.business }),
            PackingItem(name: "Business Cards", suggest: { p, _ in p.business }),
            PackingItem(name: "Notebook", suggest: { p, _ in p.business }),
        ]),
        (.gym, [
            PackingItem(name: "Workout Clothes", per: .few, suggest: { p, _ in p.gym }),
            PackingItem(name: "Sports Shoes", suggest: { p, _ in p.gym }),
            PackingItem(name: "Gym Towel", suggest: { p, _ in p.gym }),
            PackingItem(name: "Water Bottle", suggest: { p, _ in p.gym }),
            PackingItem(name: "Electrolyte Packets", suggest: { p, _ in p.gym }),
            PackingItem(name: "Gym Bag", suggest: { p, _ in p.gym }),
            PackingItem(name: "Ankle Socks", per: .day, suggest: { p, _ in p.gym }),
            PackingItem(name: "Yoga Mat", suggest: { p, g in g != "male" && p.gym }),
            PackingItem(name: "Protein Shaker", suggest: { p, _ in p.gym }),
        ]),
        (.beach, [
            PackingItem(name: "Swimming Trunks", suggest: { p, g in g != "female" && p.beach }),
            PackingItem(name: "Bikini", suggest: { p, g in g != "male" && p.beach }),
            PackingItem(name: "Swimsuit", suggest: { p, g in g != "male" && p.beach }),
            PackingItem(name: "Beach Towel", suggest: { p, _ in p.beach }),
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.beach }),
            PackingItem(name: "Sun Hat", suggest: { p, _ in p.beach }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.beach }),
            PackingItem(name: "Tote Bag", suggest: { p, _ in p.beach }),
            PackingItem(name: "Waterproof Phone Case", suggest: { p, _ in p.beach }),
            PackingItem(name: "Aloe Vera Gel", shared: true, suggest: { p, _ in p.beach }),
            PackingItem(name: "Snorkel Set", suggest: { p, _ in p.beach }),
            PackingItem(name: "Portable Speaker", shared: true, suggest: { p, _ in p.beach }),
            PackingItem(name: "UV Protection Shirt", suggest: { p, _ in p.beach }),
        ]),
        (.swimming, [
            PackingItem(name: "Goggles", suggest: { p, _ in p.swimming }),
            PackingItem(name: "Swim Cap", suggest: { p, _ in p.swimming }),
            PackingItem(name: "Aqua Shoes", suggest: { p, _ in p.swimming }),
            PackingItem(name: "Waterproof Phone Case", suggest: { p, _ in p.swimming }),
        ]),
        (.snowSports, [
            PackingItem(name: "Thermal Underwear", suggest: { p, _ in p.ski }),
            PackingItem(name: "Ski Jacket", suggest: { p, _ in p.ski }),
            PackingItem(name: "Ski Pants", suggest: { p, _ in p.ski }),
            PackingItem(name: "Gloves", suggest: { p, _ in p.ski }),
            PackingItem(name: "Beanie", suggest: { p, _ in p.ski }),
            PackingItem(name: "Ski Goggles", suggest: { p, _ in p.ski }),
            PackingItem(name: "Wool Socks", suggest: { p, _ in p.ski }),
            PackingItem(name: "Ski Boots", suggest: { p, _ in p.ski }),
            PackingItem(name: "First Aid Kit", shared: true, suggest: { p, _ in p.ski }),
        ]),
        (.hiking, [
            PackingItem(name: "Hiking Boots", suggest: { p, _ in p.hiking }),
            PackingItem(name: "Hiking Socks", per: .day, suggest: { p, _ in p.hiking }),
            PackingItem(name: "Backpack", suggest: { p, _ in p.hiking }),
            PackingItem(name: "Rain Jacket", suggest: { p, _ in p.hiking && p.rainy }),
            PackingItem(name: "Waterproof Backpack Cover", suggest: { p, _ in p.hiking && p.rainy }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.hiking }),
            PackingItem(name: "Insect Repellent", shared: true, suggest: { p, _ in p.hiking }),
            PackingItem(name: "Snacks", suggest: { p, _ in p.hiking }),
            PackingItem(name: "Hydration Pack", suggest: { p, _ in p.hiking }),
            PackingItem(name: "First Aid Kit", shared: true, suggest: { p, _ in p.hiking }),
            PackingItem(name: "Band-Aids", shared: true, suggest: { p, _ in p.hiking }),
            PackingItem(name: "Portable Speaker", shared: true, suggest: { p, _ in p.hiking }),
        ]),
        (.camping, [
            PackingItem(name: "Tent", shared: true, suggest: { p, _ in p.camping }),
            PackingItem(name: "Sleeping Bag", suggest: { p, _ in p.camping }),
            PackingItem(name: "Camp Stove", shared: true, suggest: { p, _ in p.camping }),
            PackingItem(name: "Food", suggest: { p, _ in p.camping }),
            PackingItem(name: "Backpack", suggest: { p, _ in p.camping }),
            PackingItem(name: "Snacks", suggest: { p, _ in p.camping }),
            PackingItem(name: "Insect Repellent", shared: true, suggest: { p, _ in p.camping }),
            PackingItem(name: "First Aid Kit", shared: true, suggest: { p, _ in p.camping }),
            PackingItem(name: "Firestarter", shared: true, suggest: { p, _ in p.camping }),
            PackingItem(name: "Portable Speaker", shared: true, suggest: { p, _ in p.camping }),
        ]),
        (.rainyWeather, [
            PackingItem(name: "Umbrella", shared: true, suggest: { p, _ in p.rainy }),
            PackingItem(name: "Rain Jacket", suggest: { p, _ in p.rainy }),
            PackingItem(name: "Waterproof Backpack Cover", suggest: { p, _ in p.rainy }),
            PackingItem(name: "Poncho", suggest: { p, _ in p.rainy }),
            PackingItem(name: "Trench Coat", suggest: { p, g in g != "male" && p.rainy }),
            PackingItem(name: "Rain Boots", suggest: { p, _ in p.rainy }),
        ]),
        (.hotSunnyWeather, [
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.hot }),
            PackingItem(name: "Sun Hat", suggest: { p, _ in p.hot }),
            PackingItem(name: "Reusable Water Bottle", suggest: { p, _ in p.hot }),
            PackingItem(name: "Visor", suggest: { p, _ in p.hot }),
            PackingItem(name: "Aloe Vera Gel", shared: true, suggest: { p, _ in p.hot }),
            PackingItem(name: "Portable Fan", shared: true, suggest: { p, _ in p.hot }),
        ]),
        (.snowyWeather, [
            PackingItem(name: "Thermal Socks", per: .day, suggest: { p, _ in p.snowy }),
            PackingItem(name: "Scarf", suggest: { p, _ in p.snowy }),
            PackingItem(name: "Snow Boots", suggest: { p, _ in p.snowy }),
            PackingItem(name: "Hand Warmers", suggest: { p, _ in p.snowy }),
            PackingItem(name: "Thermal Underwear", suggest: { p, _ in p.snowy }),
            PackingItem(name: "Heavy Puffer Jacket", suggest: { p, _ in p.snowy }),
        ]),
        (.windyWeather, [
            PackingItem(name: "Lip Balm", suggest: { p, _ in p.windy }),
            PackingItem(name: "Windbreaker Jacket", suggest: { p, _ in p.windy }),
            PackingItem(name: "Hair Ties", suggest: { p, g in g != "male" && p.windy }),
            PackingItem(name: "Eye Drops", shared: true, suggest: { p, _ in p.windy }),
        ]),
        // Every item here is `p.cold` alone. Snow implies cold — the profile
        // builder sets `cold` when the forecast says snow — so these still
        // fire on a snowy trip without each rule repeating `|| p.snowy`.
        (.coldWeather, [
            PackingItem(name: "Warm Boots", suggest: { p, _ in p.cold }),
            PackingItem(name: "Beanie", suggest: { p, _ in p.cold }),
            PackingItem(name: "Ear Muffs", suggest: { p, _ in p.cold }),
            PackingItem(name: "Scarf", suggest: { p, _ in p.cold }),
            PackingItem(name: "Heavy Coat", suggest: { p, _ in p.cold }),
            PackingItem(name: "Wool Socks", suggest: { p, _ in p.cold }),
            PackingItem(name: "Thermal Underwear", suggest: { p, _ in p.cold }),
            PackingItem(name: "Fleece Sweater", suggest: { p, _ in p.cold }),
            PackingItem(name: "Bomber Jacket", suggest: { p, _ in p.cold }),
            PackingItem(name: "Hoodie", suggest: { p, _ in p.cold }),
            PackingItem(name: "Fleece Vest", suggest: { p, _ in p.cold }),
            PackingItem(name: "Puffer Vest", suggest: { p, _ in p.cold }),
            PackingItem(name: "Mittens", suggest: { p, _ in p.cold }),
        ]),
        (.nightOut, [
            PackingItem(name: "Dress", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Mini Dress", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Maxi Dress", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Cocktail Dress", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Heels", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Dress Shoes", suggest: { p, g in g != "female" && p.nightOut }),
            PackingItem(name: "Polo Shirt", per: .few, suggest: { p, g in g != "female" && p.nightOut }),
            PackingItem(name: "Blazer", suggest: { p, _ in p.nightOut }),
            PackingItem(name: "Clutch Purse", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Perfume/Cologne", suggest: { p, _ in p.nightOut }),
            PackingItem(name: "Makeup Kit", suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Hair Styling Products", suggest: { p, _ in p.nightOut }),
            PackingItem(name: "Watch", suggest: { p, _ in p.nightOut }),
            PackingItem(name: "Fashion Tape", shared: true, suggest: { p, g in g != "male" && p.nightOut }),
            PackingItem(name: "Jumpsuit", suggest: { p, _ in p.nightOut }),
        ]),
        (.baby, [
            PackingItem(name: "Diapers", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Baby Wipes", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Baby Bottle", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Baby Clothes", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Diaper Bag", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Stroller", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Portable Baby Monitor", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Crayons", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Swim Diapers", shared: true, suggest: { p, _ in p.baby && (p.beach || p.swimming) }),
            PackingItem(name: "Baby Carrier", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Pacifiers & Teethers", suggest: { p, _ in p.baby }),
            PackingItem(name: "Baby Formula", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Baby-Safe Sunscreen", shared: true, suggest: { p, _ in p.baby && (p.beach || p.swimming) }),
            PackingItem(name: "Favorite Toy", shared: true, suggest: { p, _ in p.baby }),
            PackingItem(name: "Travel Potty Seat", shared: true, suggest: { p, _ in p.baby }),
        ]),
        (.themePark, [
            PackingItem(name: "Sneakers", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.themePark && p.hot }),
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Sun Hat", suggest: { p, _ in p.themePark && p.hot }),
            PackingItem(name: "Power Bank", shared: true, suggest: { p, _ in p.themePark }),
            PackingItem(name: "Camera", shared: true, suggest: { p, _ in p.themePark }),
            PackingItem(name: "Backpack", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Snacks", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Fanny Pack", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Blister Bandages", shared: true, suggest: { p, _ in p.themePark }),
            PackingItem(name: "Park Ticket", suggest: { p, _ in p.themePark }),
            PackingItem(name: "Crossbody Bag", suggest: { p, _ in p.themePark }),
        ]),
        (.festival, [
            PackingItem(name: "Tent", shared: true, suggest: { p, _ in p.festival }),
            PackingItem(name: "Sleeping Bag", suggest: { p, _ in p.festival }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.festival && p.hot }),
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.festival }),
            PackingItem(name: "Sun Hat", suggest: { p, _ in p.festival && p.hot }),
            PackingItem(name: "Power Bank", shared: true, suggest: { p, _ in p.festival }),
            PackingItem(name: "Raincoat", suggest: { p, _ in p.festival && p.rainy }),
            PackingItem(name: "Fanny Pack", suggest: { p, _ in p.festival }),
            PackingItem(name: "Clear Backpack", suggest: { p, _ in p.festival }),
            PackingItem(name: "Bandana", suggest: { p, _ in p.festival }),
            PackingItem(name: "Cowboy Hat", suggest: { p, _ in p.festival }),
            PackingItem(name: "Ear Plugs", shared: true, suggest: { p, _ in p.festival }),
            PackingItem(name: "Body Glitter", shared: true, suggest: { p, _ in p.festival }),
            PackingItem(name: "Folding Hand Fan", shared: true, suggest: { p, _ in p.festival }),
            PackingItem(name: "Wristband", suggest: { p, _ in p.festival }),
            PackingItem(name: "Crossbody Bag", suggest: { p, _ in p.festival }),
        ]),
        (.roadTrip, [
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Power Bank", shared: true, suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Camera", shared: true, suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Headphones", suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Snacks", suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Car Charger", shared: true, suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "First Aid Kit", shared: true, suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Travel Pillow", suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Car Blanket", shared: true, suggest: { p, _ in p.roadTrip && p.cold }),
            PackingItem(name: "Car Sunshade", shared: true, suggest: { p, _ in p.roadTrip && p.hot }),
            PackingItem(name: "Paper Maps", shared: true, suggest: { p, _ in p.roadTrip }),
            PackingItem(name: "Baby Car Seat", shared: true, suggest: { p, _ in p.roadTrip && p.baby }),
        ]),
        (.citySightseeing, [
            PackingItem(name: "Sneakers", suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Camera", shared: true, suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Sunglasses", suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Sun Hat", suggest: { p, _ in p.citySightseeing && p.hot }),
            PackingItem(name: "Sunscreen", shared: true, suggest: { p, _ in p.citySightseeing && p.hot }),
            PackingItem(name: "Power Bank", shared: true, suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Backpack", suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Raincoat", suggest: { p, _ in p.citySightseeing && p.rainy }),
            PackingItem(name: "Travel Guidebook", shared: true, suggest: { p, _ in p.citySightseeing }),
            PackingItem(name: "Portable Umbrella", shared: true, suggest: { p, _ in p.citySightseeing && p.rainy }),
        ]),
        (.dining, [
            PackingItem(name: "Dress", suggest: { p, g in g != "male" && p.dining }),
            PackingItem(name: "Dress Shoes", suggest: { p, g in g != "female" && p.dining }),
            PackingItem(name: "Blazer", suggest: { p, _ in p.dining }),
            PackingItem(name: "Button-Down Shirts", suggest: { p, g in g != "female" && p.dining }),
            PackingItem(name: "Dress Pants", suggest: { p, g in g != "female" && p.dining }),
            PackingItem(name: "Heels", suggest: { p, g in g != "male" && p.dining }),
            PackingItem(name: "Tie", suggest: { p, g in g != "female" && p.dining }),
        ]),
        (.cruise, [
            PackingItem(name: "Matching Set", suggest: { p, _ in p.cruise }),
            PackingItem(name: "Beach Kimono", suggest: { p, _ in p.cruise }),
            PackingItem(name: "Floral Top", suggest: { p, _ in p.cruise }),
            PackingItem(name: "Panama Hat", suggest: { p, _ in p.cruise }),
            PackingItem(name: "Motion Sickness Medication", shared: true, suggest: { p, _ in p.cruise }),
            PackingItem(name: "Waterproof Sandals", suggest: { p, _ in p.cruise }),
        ]),
    ]

    /// Port of lib/packing-items.js's `ITEM_DB[cat].find(i => i.name === name)`
    /// lookup PackingListViewModel's defaultQty uses - a custom (user-typed)
    /// item has no match here and is treated as not shared, same as web.
    static func isShared(category: PackingCategory, name: String) -> Bool {
        guard let entry = all.first(where: { $0.category == category }) else { return false }
        return entry.items.first(where: { $0.name == name })?.shared ?? false
    }

    /// Scaling tier for an item, same lookup as `isShared`. A custom
    /// (user-typed) item has no match and defaults to one per traveler.
    static func qtyScale(category: PackingCategory, name: String) -> PackingItem.QtyScale {
        guard let entry = all.first(where: { $0.category == category }) else { return .trip }
        return entry.items.first(where: { $0.name == name })?.per ?? .trip
    }
}
