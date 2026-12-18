import Testing
@testable import PackmatesNative
import Foundation

@Suite("Community traveller activities and destinations")
struct TravelerActivityInferenceTests {
    // MARK: - Inferring activities

    @Test("an explicit choice is never overridden")
    func explicitWins() {
        let out = TravelerActivityInference.activities(
            bio: "I live for the beach and street food",
            destinations: ["Bali"],
            existing: ["Camping"]
        )
        #expect(out == ["Camping"])
    }

    @Test("reads activities out of the welcome message")
    func readsBio() {
        let out = TravelerActivityInference.activities(
            bio: "Architect by day, explorer by weekend. I chase sunsets, street food and hidden museums.",
            destinations: [],
            existing: []
        )
        #expect(out.contains("City Sightseeing"))
        #expect(out.contains("Dining"))
    }

    @Test("every inferred activity maps to a real travel style")
    func inferredActivitiesProduceStyles() {
        // The whole point: Travel Styles is derived from activities, so an
        // activity that maps to nothing would leave that section empty.
        let out = TravelerActivityInference.activities(
            bio: "Hiking, skiing, festivals and wine. Weekend city breaks and the odd cruise.",
            destinations: [],
            existing: []
        )
        #expect(!out.isEmpty)
        // Not a 1:1 count — styles are deduped, and Festival and City
        // Sightseeing are both "Cultural". What matters is that no
        // inferred activity maps to nothing.
        for activity in out {
            #expect(DiscoverRepository.activityToStyle[activity] != nil, "no style for \(activity)")
        }
        #expect(!DiscoverRepository.stylesFromActivities(out).isEmpty)
    }

    @Test("falls back to the destinations the person listed")
    func fallsBackToDestinations() {
        let beach = TravelerActivityInference.activities(bio: "", destinations: ["Bali", "Maldives"], existing: [])
        #expect(beach == ["Beach"])

        let ski = TravelerActivityInference.activities(bio: nil, destinations: ["Aspen"], existing: [])
        #expect(ski == ["Snow Sports"])
    }

    @Test("says nothing when the person gave nothing to go on")
    func inventsNothing() {
        #expect(TravelerActivityInference.activities(bio: "", destinations: [], existing: []).isEmpty)
        #expect(TravelerActivityInference.activities(bio: "hello there", destinations: ["Nowhere"], existing: []).isEmpty)
    }

    @Test("stops before the card turns into a tag cloud")
    func capped() {
        let out = TravelerActivityInference.activities(
            bio: "beach swimming hiking camping skiing gym business nightlife festival museums food cruise",
            destinations: [],
            existing: []
        )
        #expect(out.count <= 4)
    }

    // MARK: - One country, one chip

    @Test("splits the ways people actually write several places in one box")
    func splitsCombinedEntries() {
        #expect(DiscoverRepository.splitDestinations(["France, Italy & Spain"]) == ["France", "Italy", "Spain"])
        #expect(DiscoverRepository.splitDestinations(["Japan / Korea"]) == ["Japan", "Korea"])
        #expect(DiscoverRepository.splitDestinations(["Peru; Chile"]) == ["Peru", "Chile"])
    }

    @Test("leaves a qualified single place alone")
    func keepsParenthesisedNames() {
        #expect(DiscoverRepository.splitDestinations(["Georgia (Caucasus)"]) == ["Georgia (Caucasus)"])
    }

    @Test("drops repeats and empties rather than rendering a blank card")
    func dedupesAndCleans() {
        #expect(DiscoverRepository.splitDestinations(["Italy, italy", "  ", "Italy"]) == ["Italy"])
        #expect(DiscoverRepository.splitDestinations(["Spain,,Portugal, "]) == ["Spain", "Portugal"])
    }

    @Test("an already-clean list is untouched")
    func passesThroughCleanInput() {
        let places = ["Santorini", "Havana", "Lisbon", "Marrakech", "Kyoto"]
        #expect(DiscoverRepository.splitDestinations(places) == places)
    }
}
