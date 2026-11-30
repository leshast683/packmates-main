import Foundation

/// Literal port of lib/badge-levels.js's BADGE_TIERS + getBadgeTier().
struct BadgeTier: Sendable, Equatable {
    let name: String
    let min: Int
}

enum BadgeLevels {
    static let tiers: [BadgeTier] = [
        BadgeTier(name: "Beginner", min: 0),
        BadgeTier(name: "Adventurer", min: 100),
        BadgeTier(name: "Wanderer", min: 250),
        BadgeTier(name: "Explorer", min: 500),
        BadgeTier(name: "Globetrotter", min: 1000),
        BadgeTier(name: "World Citizen", min: 2000),
    ]

    /// Highest tier whose `min` is at or below the total.
    static func tier(for totalItemsPacked: Int) -> BadgeTier {
        tiers.last { totalItemsPacked >= $0.min } ?? tiers[0]
    }
}
