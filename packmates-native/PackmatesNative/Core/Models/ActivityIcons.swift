import Foundation

/// Port of discover.html's activityIcon()/REAL_ACTIVITY_ICONS/
/// ACTIVITY_ICON_RULES — maps a CommunityTraveler's favorite activity
/// string to the same emoji icon the web app shows next to it, so a
/// traveler's card/profile reads identically on both platforms.
enum ActivityIcons {
    /// Real users' favorite_activities are the exact 15 category strings
    /// from newTrip.html's own activity chips / welcomeTour.html's
    /// onboarding slide — checked before the free-text keyword rules
    /// below (which are tuned for the Community Traveler mock bios) so
    /// e.g. "Theme Park" doesn't wrongly match the hiking-trail rule.
    private static let realActivityIcons: [String: String] = [
        "Beach": "🏖️", "Hiking": "🥾", "Camping": "🏕️", "Swimming": "🏊", "Snow Sports": "⛷️",
        "Gym": "🏋️", "Business Trip": "💼", "Night Out": "🌃", "Baby": "👶", "Theme Park": "🎢",
        "Festival": "🎉", "Road Trip": "🚗", "City Sightseeing": "🏙️", "Dining": "🍽️", "Cruise": "🚢",
    ]

    /// Each rule is matched by case-insensitive substring, same semantics
    /// as the web app's case-insensitive regex rules — just expressed as
    /// keyword lists instead of a regex literal.
    private static let keywordRules: [(keywords: [String], icon: String)] = [
        (["walk", "tour"], "🚶"), (["food", "market", "culinary", "cook", "dining", "dinner"], "🍜"),
        (["museum", "art", "galler"], "🏛️"), (["hik", "trek", "mountain", "trail", "park"], "🥾"),
        (["wine"], "🍷"), (["photo"], "📷"), (["train"], "🚆"),
        (["coast"], "🌊"), (["wildlife", "safari"], "🦁"), (["dive", "scuba", "snorkel"], "🤿"), (["surf"], "🏄"),
        (["beach", "camp"], "🏕️"), (["yoga", "wellness", "spa", "hot spring", "retreat"], "🧘"), (["temple", "heritage", "spirit"], "🛕"),
        (["jazz", "dance", "salsa"], "💃"), (["garden"], "🌿"), (["ski"], "⛷️"), (["bik", "cycl"], "🚴"), (["whale"], "🐋"),
        (["desert", "jeep", "off-road"], "🚙"), (["shop"], "🛍️"), (["café", "coffee"], "☕"), (["kayak"], "🛶"), (["solo"], "🧍"),
    ]

    static func icon(for activity: String) -> String {
        if let real = realActivityIcons[activity] { return real }
        let lower = activity.lowercased()
        if let hit = keywordRules.first(where: { rule in rule.keywords.contains { lower.contains($0) } }) {
            return hit.icon
        }
        return "📌"
    }
}
