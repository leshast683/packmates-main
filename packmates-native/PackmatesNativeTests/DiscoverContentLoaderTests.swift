import Testing
@testable import PackmatesNative

@Suite("DiscoverContentLoader")
struct DiscoverContentLoaderTests {
    @Test("all 6 bundled JSON resources load with the expected counts")
    func loadsExpectedCounts() {
        #expect(DiscoverContentLoader.destinations.count == 12)
        #expect(DiscoverContentLoader.demoTravelers.count == 8)
        #expect(DiscoverContentLoader.sharedTrips.count == 3)
        #expect(DiscoverContentLoader.briefFallback.count == 3)
        #expect(DiscoverContentLoader.realMemberDests.count == 8)
        #expect(DiscoverContentLoader.realMemberColors.count == 8)
    }

    @Test("demo traveler data round-trips with full nested detail intact")
    func demoTravelerNestedDataIntact() {
        let sofia = DiscoverContentLoader.demoTravelers.first { $0.name == "Sofia Martinez" }
        #expect(sofia != nil)
        #expect(sofia?.packingLists.count == 3)
        #expect(sofia?.recentTrips.count == 3)
        #expect(sofia?.places == ["Santorini", "Havana", "Lisbon", "Marrakech", "Kyoto"])
        #expect(sofia?.isReal == false)
    }

    @Test("shared trip itinerary and packing data loaded correctly")
    func sharedTripDataIntact() {
        let amalfi = DiscoverContentLoader.sharedTrips.first { $0.dest == "Amalfi Coast Road Trip" }
        #expect(amalfi != nil)
        #expect(amalfi?.itinerary.count == 7)
        #expect(amalfi?.packing.count == 8)
        #expect(amalfi?.packing.first?.items.contains("Swimsuit") == true)
    }

    @Test("brief fallback keyed by exact destination name, matching shared trips")
    func briefFallbackKeysMatchSharedTrips() {
        for trip in DiscoverContentLoader.sharedTrips {
            #expect(DiscoverContentLoader.briefFallback[trip.dest] != nil, "No brief fallback for \(trip.dest)")
        }
    }
}
