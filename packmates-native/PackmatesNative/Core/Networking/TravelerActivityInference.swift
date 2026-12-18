import Foundation

/// Gives a community traveller favourite activities when they never picked
/// any.
///
/// Demo travellers are authored with both activities and travel styles.
/// Real ones only have whatever they set in Profile, and most set nothing
/// — so their card showed no activities, and since travel styles are
/// derived from activities, no styles either. Two empty sections where the
/// demo profiles are full.
///
/// Read, in order, from what the person actually wrote: their bio (the
/// welcome message on their profile), then the destinations they listed.
/// Never a guess dressed as a fact — every activity here traces back to a
/// word they chose.
///
/// An explicit `favorite_activities` always wins; this only fills a blank.
enum TravelerActivityInference {
    /// Vocabulary is deliberately the keys of
    /// `DiscoverRepository.activityToStyle`, so an inferred activity
    /// produces a real travel style rather than a label that maps to
    /// nothing.
    private static let bioKeywords: [(activity: String, words: [String])] = [
        ("Beach",            ["beach", "beaches", "sand", "coast", "coastal", "seaside", "island", "islands", "tropic"]),
        ("Swimming",         ["swim", "snorkel", "diving", "scuba", "surf"]),
        ("Hiking",           ["hike", "hiking", "trek", "trail", "mountain", "summit", "alps", "peaks"]),
        ("Camping",          ["camp", "campfire", "tent", "backpacking", "wilderness", "off-grid", "off the grid"]),
        ("Snow Sports",      ["ski", "skiing", "snowboard", "snow", "alpine", "powder"]),
        ("Gym",              ["gym", "running", "marathon", "yoga", "fitness", "climbing"]),
        ("Business Trip",    ["business", "conference", "work trip", "remote work", "digital nomad"]),
        ("Night Out",        ["nightlife", "night out", "bars", "clubs", "dancing"]),
        ("Festival",         ["festival", "festivals", "carnival", "concert", "live music"]),
        ("City Sightseeing", ["city", "cities", "museum", "museums", "architecture", "sightseeing", "culture", "cultural", "history", "historic", "gallery"]),
        ("Dining",           ["food", "foodie", "cuisine", "restaurant", "street food", "wine", "coffee", "culinary", "eating"]),
        ("Cruise",           ["cruise", "sailing", "yacht", "boat"]),
    ]

    /// More than this and the card stops reading like a person and starts
    /// reading like a tag cloud.
    private static let maxInferred = 4

    static func activities(bio: String?, destinations: [String], existing: [String]) -> [String] {
        guard existing.isEmpty else { return existing }

        var found: [String] = []
        let haystack = (bio ?? "").lowercased()
        if !haystack.isEmpty {
            for (activity, words) in bioKeywords
            where words.contains(where: { haystack.contains($0) }) {
                found.append(activity)
                if found.count == maxInferred { return found }
            }
        }

        /* Nothing in the words, so fall back to the places. The engine
           already knows which destinations are beach and which are ski —
           the same lists that decide whether a trip there needs a swimsuit
           or snow boots — so this reuses them rather than inventing a
           second opinion about Bali. */
        for destination in destinations {
            let dest = destination.lowercased()
            if TripProfileBuilder.beachDests.contains(where: { dest.contains($0) }), !found.contains("Beach") {
                found.append("Beach")
            }
            if TripProfileBuilder.skiDests.contains(where: { dest.contains($0) }), !found.contains("Snow Sports") {
                found.append("Snow Sports")
            }
            if found.count >= maxInferred { break }
        }

        return Array(found.prefix(maxInferred))
    }
}
