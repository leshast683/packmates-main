import Testing
@testable import PackmatesNative
import Foundation

/// `trips.data` is one JSON blob written by two different clients, and
/// nothing at the database level enforces a shape. The failure mode when
/// they disagree is not a parse error on one field — `fetchTrips` decodes
/// an *array*, so one undecodable row throws for the whole response and
/// every trip disappears from the app at once.
///
/// That actually happened with `airline`: newTrip.html writes the full
/// PACKMATES_AIRLINES entry, this app writes the name, and `String?` could
/// only read one of them.
@Suite("Trip wire shape")
struct TripCodableTests {

    private func decodeTrip(airlineJSON: String) throws -> Trip {
        let json = """
        {
          "id": "abc123",
          "destination": "Lisbon",
          "travelers": 2,
          "activityCategories": [],
          "activities": [],
          "weatherTags": [],
          "airline": \(airlineJSON)
        }
        """
        return try JSONDecoder().decode(Trip.self, from: Data(json.utf8))
    }

    @Test("decodes the airline name this app writes")
    func decodesPlainString() throws {
        let trip = try decodeTrip(airlineJSON: #""TAP Air Portugal""#)
        #expect(trip.airline?.name == "TAP Air Portugal")
    }

    @Test("decodes the full airline object newTrip.html writes")
    func decodesWebObject() throws {
        // The real shape from PACKMATES_AIRLINES, nested fields and all —
        // the extra keys must be ignored rather than throw.
        let trip = try decodeTrip(airlineJSON: """
        {
          "name": "TAP Air Portugal",
          "iata": "TP",
          "carry": { "dims": "55x40x20 cm", "weight": "8 kg" },
          "checked": { "weight": "23 kg", "fee": "Included" }
        }
        """)
        #expect(trip.airline?.name == "TAP Air Portugal")
    }

    @Test("decodes a missing or null airline")
    func decodesAbsent() throws {
        #expect(try decodeTrip(airlineJSON: "null").airline == nil)
    }

    @Test("encodes back to the plain name the web can read")
    func encodesAsString() throws {
        // index.js:569 accepts either shape, so emitting the name is safe
        // and it looks the rest back up from PACKMATES_AIRLINES by name.
        let trip = try decodeTrip(airlineJSON: #""Ryanair""#)
        let data = try JSONEncoder().encode(trip)
        let raw = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(raw["airline"] as? String == "Ryanair")
    }

    @Test("one bad row must not take the whole array down")
    func arrayWithMixedShapes() throws {
        // The actual regression: a web-written trip sitting next to a
        // native-written one in the same fetchTrips response.
        let json = """
        [
          { "id": "a", "destination": "Lisbon", "travelers": 1,
            "activityCategories": [], "activities": [], "weatherTags": [],
            "airline": "Ryanair" },
          { "id": "b", "destination": "Porto", "travelers": 1,
            "activityCategories": [], "activities": [], "weatherTags": [],
            "airline": { "name": "TAP Air Portugal", "iata": "TP" } }
        ]
        """
        let trips = try JSONDecoder().decode([Trip].self, from: Data(json.utf8))
        #expect(trips.count == 2)
        #expect(trips.map(\.airline?.name) == ["Ryanair", "TAP Air Portugal"])
    }
}
