import Testing
@testable import PackmatesNative
import Foundation

/// Live network tests against the real Open-Meteo API (no key needed, no
/// mocking — these are the same public endpoints newTrip.html calls).
@Suite("OpenMeteoClient (live)")
struct OpenMeteoClientTests {
    @Test("autocomplete suggestions for a well-known city return populated places only")
    func suggestionsReturnPopulatedPlaces() async throws {
        let results = await OpenMeteoClient.suggestions(for: "Tokyo", language: "en")
        #expect(!results.isEmpty)
        #expect(results.contains { $0.name.lowercased().contains("tokyo") })
        #expect(results.count <= 6)
    }

    @Test("geocodeLookup returns a single best match")
    func geocodeLookupReturnsSingleMatch() async throws {
        let result = await OpenMeteoClient.geocodeLookup(city: "Paris", language: "en")
        #expect(result != nil)
        #expect(result?.name.lowercased().contains("paris") == true)
    }

    @Test("fetchWeather + weatherToTags produces a real summary for a known-hot destination")
    func weatherFetchAndTagging() async throws {
        guard let place = await OpenMeteoClient.geocodeLookup(city: "Dubai", language: "en") else {
            Issue.record("geocodeLookup returned nil for Dubai")
            return
        }
        // A near-term window (within 15 days) so this exercises the
        // forecast branch, not the historical-archive branch.
        let calendar = Calendar(identifier: .gregorian)
        let formatter: (Date) -> String = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            f.timeZone = TimeZone(identifier: "UTC")
            return f.string(from: $0)
        }
        let start = Date().addingTimeInterval(86400 * 2)
        let end = Date().addingTimeInterval(86400 * 4)

        let weather = await OpenMeteoClient.fetchWeather(
            latitude: place.latitude, longitude: place.longitude,
            startDate: formatter(start), endDate: formatter(end)
        )
        #expect(weather != nil)
        if let weather {
            #expect(weather.tempMax != nil)
            // Not asserting "warm" is present — weather is real and
            // variable — just that tag derivation runs without crashing
            // and returns a valid subset of the known tag set.
            let tags = OpenMeteoClient.weatherToTags(weather)
            let validTags: Set<String> = ["warm", "cold", "rain", "snow", "wind"]
            #expect(tags.allSatisfy { validTags.contains($0) })
        }
        _ = calendar
    }
}
