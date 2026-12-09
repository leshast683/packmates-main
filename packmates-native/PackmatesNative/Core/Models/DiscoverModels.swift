import Foundation

/// Mirrors DiscoverContent/destinations.json (DESTS in discover.html) —
/// static Trending Destinations content, no backend.
struct DiscoverDestination: Codable, Sendable, Identifiable {
    let name: String
    let country: String
    let img: String
    let fallback: String
    let trips: String
    var id: String { name }
}

struct PackingListSummary: Codable, Sendable, Identifiable {
    let name: String
    let items: Int
    let status: String
    var id: String { name }
}

struct RecentTripSummary: Codable, Sendable, Identifiable {
    let name: String
    let date: String
    let status: String
    var id: String { name }
}

/// A Community Traveler card — either one of the 8 fabricated demo
/// travelers (ported verbatim, per the user's full-parity choice) or a
/// real opted-in user, constructed from `get_discoverable_travelers()`.
/// Mirrors TRAVELERS' shape in discover.html plus the extra fields real
/// users get (userId/avatarImg/itemsPacked/isReal — absent for demo
/// travelers, matching the web app's `TRAVELERS.push({..., isReal: true})`
/// pattern exactly).
struct CommunityTraveler: Sendable, Identifiable {
    let name: String
    let city: String
    let trips: Int
    let countries: Int
    let followers: Int
    let avatar: String
    let gender: String
    let color: String
    let coverDest: String
    let memberSince: String
    let level: String
    let travelStyles: [String]
    let bio: String
    let places: [String]
    let activities: [String]
    let packingLists: [PackingListSummary]
    let recentTrips: [RecentTripSummary]
    var userId: UUID?
    var itemsPacked: Int = 0
    var isReal = false

    var id: String { userId?.uuidString ?? name }

    /// Matches `_followKey(t)` — a real user's own id, or the demo
    /// avatar code for fabricated travelers.
    var followKey: String { userId?.uuidString ?? avatar }

    init(
        name: String, city: String, trips: Int, countries: Int, followers: Int, avatar: String,
        gender: String, color: String, coverDest: String, memberSince: String, level: String,
        travelStyles: [String], bio: String, places: [String], activities: [String],
        packingLists: [PackingListSummary], recentTrips: [RecentTripSummary],
        userId: UUID? = nil, itemsPacked: Int = 0, isReal: Bool = false
    ) {
        self.name = name; self.city = city; self.trips = trips; self.countries = countries
        self.followers = followers; self.avatar = avatar; self.gender = gender; self.color = color
        self.coverDest = coverDest; self.memberSince = memberSince; self.level = level
        self.travelStyles = travelStyles; self.bio = bio; self.places = places; self.activities = activities
        self.packingLists = packingLists; self.recentTrips = recentTrips
        self.userId = userId; self.itemsPacked = itemsPacked; self.isReal = isReal
    }
}

// Custom Decodable: userId/itemsPacked/isReal are genuinely absent from
// the demo travelers.json (only ever added for real users at construction
// time, not present in the static bundled data) — Swift's synthesized
// Decodable would require those keys present regardless of their default
// values, which real demo data doesn't have. Same bug class already fixed
// once for NotificationSettings/PrivacySettings.
extension CommunityTraveler: Decodable {
    private enum CodingKeys: String, CodingKey {
        case name, city, trips, countries, followers, avatar, gender, color, coverDest,
             memberSince, level, travelStyles, bio, places, activities, packingLists, recentTrips,
             userId, itemsPacked, isReal
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try c.decode(String.self, forKey: .name),
            city: try c.decode(String.self, forKey: .city),
            trips: try c.decode(Int.self, forKey: .trips),
            countries: try c.decode(Int.self, forKey: .countries),
            followers: try c.decode(Int.self, forKey: .followers),
            avatar: try c.decode(String.self, forKey: .avatar),
            gender: try c.decode(String.self, forKey: .gender),
            color: try c.decode(String.self, forKey: .color),
            coverDest: try c.decode(String.self, forKey: .coverDest),
            memberSince: try c.decode(String.self, forKey: .memberSince),
            level: try c.decode(String.self, forKey: .level),
            travelStyles: try c.decode([String].self, forKey: .travelStyles),
            bio: try c.decode(String.self, forKey: .bio),
            places: try c.decode([String].self, forKey: .places),
            activities: try c.decode([String].self, forKey: .activities),
            packingLists: try c.decode([PackingListSummary].self, forKey: .packingLists),
            recentTrips: try c.decode([RecentTripSummary].self, forKey: .recentTrips),
            userId: try c.decodeIfPresent(UUID.self, forKey: .userId),
            itemsPacked: try c.decodeIfPresent(Int.self, forKey: .itemsPacked) ?? 0,
            isReal: try c.decodeIfPresent(Bool.self, forKey: .isReal) ?? false
        )
    }
}

extension CommunityTraveler: Encodable {
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(city, forKey: .city)
        try c.encode(trips, forKey: .trips)
        try c.encode(countries, forKey: .countries)
        try c.encode(followers, forKey: .followers)
        try c.encode(avatar, forKey: .avatar)
        try c.encode(gender, forKey: .gender)
        try c.encode(color, forKey: .color)
        try c.encode(coverDest, forKey: .coverDest)
        try c.encode(memberSince, forKey: .memberSince)
        try c.encode(level, forKey: .level)
        try c.encode(travelStyles, forKey: .travelStyles)
        try c.encode(bio, forKey: .bio)
        try c.encode(places, forKey: .places)
        try c.encode(activities, forKey: .activities)
        try c.encode(packingLists, forKey: .packingLists)
        try c.encode(recentTrips, forKey: .recentTrips)
        try c.encodeIfPresent(userId, forKey: .userId)
        try c.encode(itemsPacked, forKey: .itemsPacked)
        try c.encode(isReal, forKey: .isReal)
    }
}

struct ItineraryDay: Codable, Sendable, Identifiable {
    let day: String
    let title: String
    let emoji: String
    let acts: [String]
    var id: String { day }
}

struct PackingCategoryItems: Codable, Sendable, Identifiable {
    let cat: String
    let items: [String]
    var id: String { cat }
}

struct TripTravelerChip: Codable, Sendable, Identifiable {
    let name: String
    let av: String
    let color: String
    let city: String
    let tag: String
    var id: String { name }
}

struct AvatarChip: Codable, Sendable {
    let i: String
    let c: String
}

/// Mirrors DiscoverContent/shared_trips.json (SHARED) — fully static demo
/// itineraries for the Inspiration section + Trip Itinerary Modal.
struct SharedTrip: Codable, Sendable, Identifiable {
    let dest: String
    let country: String
    let query: String
    let fallback: String
    let dates: String
    let avatars: [AvatarChip]
    let extra: Int
    let itinerary: [ItineraryDay]
    let packing: [PackingCategoryItems]
    let travelersList: [TripTravelerChip]
    var id: String { dest }
}

/// Mirrors DiscoverContent/brief_fallback.json — static fallback shown
/// when the AI destination brief hasn't been fetched yet or fails.
struct DestinationBrief: Codable, Sendable {
    let visa: String
    let currency: String
    let weather: String
    let safety: String
    let packingTips: [String]
}

extension String {
    /// "Florence Krolo" -> "Florence K." — a first name plus the last
    /// name's initial.
    ///
    /// Port of renderTravelerCard's
    /// `${name.split(' ')[0]} ${(name.split(' ')[1]||'').charAt(0)}.`
    /// Lived as two near-identical copies in DiscoverView and
    /// TravelerDetailView; the packmates sheet needed a third, so it's one
    /// implementation now. A single-word name is returned unchanged rather
    /// than gaining a trailing dot.
    var firstNameWithLastInitial: String {
        let parts = split(separator: " ")
        guard let first = parts.first.map(String.init) else { return self }
        guard parts.count > 1, let initial = parts[1].first else { return first }
        return "\(first) \(initial)."
    }
}
