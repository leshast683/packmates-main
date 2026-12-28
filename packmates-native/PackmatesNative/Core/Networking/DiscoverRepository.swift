import Foundation

/// Real, opted-in Community Travelers (via get_discoverable_travelers RPC,
/// unchanged) + the cosmetic follow/unfollow mechanism against
/// followed_travelers. The 8 fabricated demo travelers are static bundled
/// content (DiscoverContentLoader), not fetched from anywhere.
actor DiscoverRepository {
    private struct DiscoverableTravelerRow: Decodable {
        let userId: UUID
        let name: String?
        let avatar: String?
        let handle: String?
        let bio: String?
        let location: String?
        let gender: String?
        let favoriteActivities: [String]?
        let memberSince: String?
        let tripCount: Int?
        let countries: Int?
        let favoriteDestinations: [String]?
        let itemsPacked: Int?

        enum CodingKeys: String, CodingKey {
            case userId = "user_id", name, avatar, handle, bio, location, gender
            case favoriteActivities = "favorite_activities"
            case memberSince = "member_since"
            case tripCount = "trip_count"
            case countries
            case favoriteDestinations = "favorite_destinations"
            case itemsPacked = "items_packed"
        }
    }

    /// Maps ITEM_DB activity categories onto the same style vocabulary the
    /// demo travelers use — ported verbatim from ACTIVITY_TO_STYLE.
    /// Activities with no good fit (Baby, Theme Park, Road Trip) simply
    /// don't contribute one, matching the web app exactly.
    static let activityToStyle: [String: String] = [
        "Beach": "Beach", "Swimming": "Beach", "Hiking": "Hiking", "Camping": "Off-the-grid",
        "Snow Sports": "Sports", "Gym": "Sports", "Business Trip": "City Break", "Night Out": "City Break",
        "Festival": "Cultural", "City Sightseeing": "Cultural", "Dining": "Foodie", "Cruise": "Luxury",
    ]

    /// One country, one entry.
    ///
    /// Favourite destinations are free text, so people write "France,
    /// Italy & Spain" in a single box and it rendered as one chip for
    /// three countries — and, once destinations carry a photo each, would
    /// have been one photo for three countries too.
    static func splitDestinations(_ raw: [String]) -> [String] {
        var out: [String] = []
        for entry in raw {
            // "&" and "/" are how people join places; "(" is how they
            // qualify one ("Georgia (Caucasus)"), so it is left alone.
            let parts = entry
                .replacingOccurrences(of: " & ", with: ",")
                .replacingOccurrences(of: " / ", with: ",")
                .replacingOccurrences(of: ";", with: ",")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            for part in parts where !out.contains(where: { $0.caseInsensitiveCompare(part) == .orderedSame }) {
                out.append(part)
            }
        }
        return out
    }

    static func stylesFromActivities(_ activities: [String]) -> [String] {
        var out: [String] = []
        for activity in activities {
            if let style = activityToStyle[activity], !out.contains(style) {
                out.append(style)
            }
        }
        return out
    }

    /// Ported from _realLevelForTrips — same tier names as BadgeLevels,
    /// scaled to trip count instead of lifetime items packed (there's no
    /// way to read another person's items-packed total the way profile.html
    /// does for yourself; trip_count is real, server-computed data
    /// available for anyone marked discoverable).
    static func levelForTrips(_ n: Int) -> String {
        let tiers: [(min: Int, name: String, stars: Int)] = [
            (26, "World Citizen", 5), (13, "Globetrotter", 4), (7, "Explorer", 3),
            (4, "Wanderer", 2), (2, "Adventurer", 1), (0, "Beginner", 1),
        ]
        let tier = tiers.first { n >= $0.min } ?? tiers.last!
        return "\(tier.name) \(String(repeating: "⭐", count: tier.stars))"
    }

    /// Ported from _fmtMemberSince — `member_since` comes back from the
    /// RPC as a raw ISO 8601 timestamp, formatted client-side to "Mon
    /// YYYY" (never shown raw).
    static func formatMemberSince(_ iso: String?) -> String {
        guard let iso else { return "" }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = withFractional.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
        guard let date else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        return formatter.string(from: date)
    }

    /// Ported from _capName — real users can type their display name
    /// however they like; Community Traveler cards always show it
    /// capitalized the same consistent way.
    static func capitalizedName(_ raw: String) -> String {
        raw.split(separator: " ").map { word in
            guard let first = word.first else { return String(word) }
            return first.uppercased() + word.dropFirst().lowercased()
        }.joined(separator: " ")
    }

    /// Ported from _hashUser/_colorForUser/_destForUser — deterministic,
    /// stable across reloads (not re-randomized every time) rather than
    /// a real per-user cover photo preference, since none is stored.
    private static func hash(_ userId: UUID) -> UInt32 {
        var h: UInt32 = 0
        for byte in userId.uuidString.utf8 {
            h = h &* 31 &+ UInt32(byte)
        }
        return h
    }

    static func colorForUser(_ userId: UUID) -> String {
        let colors = DiscoverContentLoader.realMemberColors
        return colors[Int(hash(userId)) % colors.count]
    }

    static func coverDestForUser(_ userId: UUID) -> String {
        let dests = DiscoverContentLoader.realMemberDests
        return dests[Int(hash(userId)) % dests.count]
    }

    /// `limit` is the RPC's own `p_limit`. The default is what Discover
    /// shows; it is a parameter only so a test can ask for everyone.
    /// Since 20261203000001 the RPC returns a slice ordered by
    /// `md5(id || today)` — stable for a day, different the next — so
    /// with the default any particular profile is in the result only by
    /// chance, and a test that needs to find one must lift the cap.
    func fetchRealTravelers(limit: Int = 12) async -> [CommunityTraveler] {
        struct Params: Encodable { let pLimit: Int
            enum CodingKeys: String, CodingKey { case pLimit = "p_limit" }
        }
        guard let rows: [DiscoverableTravelerRow] = try? await supabase
            .rpc("get_discoverable_travelers", params: Params(pLimit: limit))
            .execute()
            .value
        else { return [] }

        return rows.map { row in
            let name = row.name.map(Self.capitalizedName) ?? "Traveler"
            let places = Self.splitDestinations(row.favoriteDestinations ?? [])
            /* Most real members never pick favourite activities, which
               left both that section and Travel Styles (derived from it)
               empty on their card while every demo profile showed four of
               each. Inferred from their own bio, then their own
               destinations — never fabricated. */
            let activities = TravelerActivityInference.activities(
                bio: row.bio, destinations: places, existing: row.favoriteActivities ?? []
            )
            return CommunityTraveler(
                name: name,
                city: row.location ?? row.handle.map { "@\($0)" } ?? "World",
                trips: row.tripCount ?? 0,
                countries: row.countries ?? 0,
                followers: 0,
                avatar: String(name.prefix(1)).uppercased(),
                gender: row.gender ?? "",
                color: Self.colorForUser(row.userId),
                coverDest: Self.coverDestForUser(row.userId),
                memberSince: Self.formatMemberSince(row.memberSince),
                level: Self.levelForTrips(row.tripCount ?? 0),
                travelStyles: Self.stylesFromActivities(activities),
                bio: row.bio ?? "",
                places: places,
                activities: activities,
                packingLists: [],
                recentTrips: [],
                userId: row.userId,
                itemsPacked: row.itemsPacked ?? 0,
                isReal: true
            )
        }
    }

    /// Case-insensitive on the key: see ProfileViewModel's note — Swift
    /// uppercases uuids, Postgres lowercases them, so an exact match
    /// misses any follow written by the other client.
    ///
    /// Compares in Swift rather than with `.ilike`. `ilike` treats `%` and
    /// `_` as wildcards — and PostgREST turns a `*` in the pattern into a
    /// `%` as well — so the key was being used as a PATTERN, not a value.
    /// Nothing user-controlled reaches it today (a real traveller's key is
    /// their uuid; a demo one is a two-letter slug), but the day an
    /// avatar or handle starts feeding this, "am I following X" silently
    /// becomes "am I following anything shaped like X". Matching on the
    /// fetched set removes the pattern from the query entirely.
    func isFollowing(userId: UUID, followKey: String) async -> Bool {
        await followedKeys(userId: userId).contains { $0.lowercased() == followKey.lowercased() }
    }

    /// Every traveler key this user has tapped "+ Packmate" on, in ONE
    /// query. The per-traveler `isFollowing` check is fine for a single
    /// card in Discover, but Profile needs the whole set — asking row by
    /// row there meant one round trip per demo traveler just to render a
    /// list, and any one of them failing silently dropped that person.
    func followedKeys(userId: UUID) async -> Set<String> {
        struct Row: Decodable { let travelerKey: String
            enum CodingKeys: String, CodingKey { case travelerKey = "traveler_key" }
        }
        let rows: [Row] = (try? await supabase
            .from("followed_travelers")
            .select("traveler_key")
            .eq("user_id", value: userId)
            .execute()
            .value) ?? []
        return Set(rows.map(\.travelerKey))
    }

    /// How many Community Travelers this user has tapped "+ Packmate" on.
    ///
    /// profile.html counts these toward the Packmates stat alongside the
    /// real `get_my_packmates()` ones — see its comment about the two
    /// being "stitched together". Native only ever counted the real ones,
    /// so following someone from Discover changed nothing on Profile.
    func followedCount(userId: UUID) async -> Int {
        struct Row: Decodable { let travelerKey: String
            enum CodingKeys: String, CodingKey { case travelerKey = "traveler_key" }
        }
        let rows: [Row] = (try? await supabase
            .from("followed_travelers")
            .select("traveler_key")
            .eq("user_id", value: userId)
            .execute()
            .value) ?? []
        return rows.count
    }

    func setFollowing(userId: UUID, followKey: String, following: Bool) async {
        struct Row: Encodable {
            let userId: UUID
            let travelerKey: String
            enum CodingKeys: String, CodingKey { case userId = "user_id", travelerKey = "traveler_key" }
        }
        if following {
            try? await supabase.from("followed_travelers")
                .upsert(Row(userId: userId, travelerKey: followKey), onConflict: "user_id,traveler_key")
                .execute()
        } else {
            try? await supabase.from("followed_travelers")
                .delete()
                .eq("user_id", value: userId)
                .eq("traveler_key", value: followKey)
                .execute()
        }
    }
}
