import Testing
@testable import PackmatesNative
import Foundation

@Suite("BadgeLevels")
struct BadgeLevelsTests {
    @Test("tier boundaries match lib/badge-levels.js exactly", arguments: [
        (0, "Beginner"), (99, "Beginner"),
        (100, "Adventurer"), (249, "Adventurer"),
        (250, "Wanderer"), (499, "Wanderer"),
        (500, "Explorer"), (999, "Explorer"),
        (1000, "Globetrotter"), (1999, "Globetrotter"),
        (2000, "World Citizen"), (50000, "World Citizen"),
    ])
    func tierBoundaries(total: Int, expectedName: String) {
        #expect(BadgeLevels.tier(for: total).name == expectedName)
    }
}

/// The four rules that decide whether the celebration fires. Each test
/// uses its own user id, so the UserDefaults keys can't collide with
/// another test's or with a real signed-in account's.
@Suite("BadgeLevelUpTracker")
struct BadgeLevelUpTrackerTests {
    private func tier(_ name: String) -> BadgeTier {
        BadgeLevels.tiers.first { $0.name == name }!
    }

    private func freshUser() -> UUID {
        let id = UUID()
        UserDefaults.standard.removeObject(forKey: "pm_last_badge_tier_\(id.uuidString)")
        return id
    }

    @Test("the first look at an account never celebrates")
    func firstLookIsSilent() {
        let user = freshUser()
        #expect(BadgeLevelUpTracker.tierIfAdvanced(to: tier("Explorer"), userId: user) == nil)
    }

    @Test("a genuine advance celebrates, and only once")
    func advanceCelebratesOnce() {
        let user = freshUser()
        _ = BadgeLevelUpTracker.tierIfAdvanced(to: tier("Adventurer"), userId: user)

        #expect(BadgeLevelUpTracker.tierIfAdvanced(to: tier("Wanderer"), userId: user)?.name == "Wanderer")
        // Same tier again (every Profile load re-checks) must stay quiet.
        #expect(BadgeLevelUpTracker.tierIfAdvanced(to: tier("Wanderer"), userId: user) == nil)
    }

    @Test("dropping a tier never celebrates")
    func droppingIsSilent() {
        let user = freshUser()
        _ = BadgeLevelUpTracker.tierIfAdvanced(to: tier("Explorer"), userId: user)
        #expect(BadgeLevelUpTracker.tierIfAdvanced(to: tier("Adventurer"), userId: user) == nil)
    }

    /// Everyone starts at Beginner, so "Beginner Level Achieved!" can
    /// never be true — not even for an account whose count somehow fell
    /// back to zero after leaving a shared trip.
    @Test("Beginner never celebrates")
    func beginnerNeverCelebrates() {
        let user = freshUser()
        _ = BadgeLevelUpTracker.tierIfAdvanced(to: tier("Wanderer"), userId: user)
        #expect(BadgeLevelUpTracker.tierIfAdvanced(to: tier("Beginner"), userId: user) == nil)
    }
}
