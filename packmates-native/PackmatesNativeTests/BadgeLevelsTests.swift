import Testing
@testable import PackmatesNative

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
