import Foundation

/// Mirrors the JS trip object stored whole in `trips.data` (jsonb) — see
/// newTrip.html's `tripData` construction. Field names match the JS
/// camelCase keys exactly since `data` is decoded/encoded as this literal
/// shape, not translated to snake_case.
struct Trip: Codable, Identifiable, Sendable, Equatable {
    var id: String
    var name: String?
    var destination: String
    var destinationLang: String?
    var destinationCountry: String?
    /// Always "YYYY-MM-DD" (an HTML date-input value) — kept as a plain
    /// String throughout, never parsed into Date, matching how
    /// TripProfileBuilder consumes it (see that file's doc comment).
    var fromDate: String?
    var toDate: String?
    var travelers: Int
    var activityCategories: [String]
    /// Itinerary activities (tripPreview.html's `{name, type}` shape) —
    /// empty for a trip created here and never opened in its itinerary
    /// view, but NOT always empty: the web app populates this with
    /// default or user-added activities the first time a trip is opened
    /// on tripPreview.html, so a trip shared with a web user can arrive
    /// with real entries.
    var activities: [TripActivity]
    var notes: String?
    var airline: AirlineName?
    /// "flying" | "car" | "train". Stored, not just a toggle for the
    /// airline field: the hints shelf offers travel games on a train
    /// journey, and nothing downstream could know the mode otherwise.
    var travelMode: String?
    var inviteCode: String?
    var weatherTags: [String]
    var createdAt: String?
    var ownerEmail: String?
    var imageUrl: String?
}

/// `trips.data.airline` has two shapes in the wild, because the two clients
/// that write it never agreed on one: newTrip.html stores the whole
/// PACKMATES_AIRLINES entry (`{name, iata, carry, checked}`), while this app
/// stores just the airline's name. Both write the same Supabase row.
///
/// Declaring it `String?` meant a single web-created trip with an airline
/// picked made the *entire* trips response undecodable — `fetchTrips` decodes
/// an array, so one bad element throws and every trip vanishes at once. That
/// reads as "I have no trips" and "creating a trip does nothing", not as a
/// parsing error. index.js:569 already normalises the same field in the other
/// direction; this is the matching half.
///
/// Encoding always emits the plain name. That collapses a web-written object
/// if a native client re-saves the trip, which loses nothing real: index.js
/// looks the full entry back up by name from PACKMATES_AIRLINES.
struct AirlineName: Codable, Sendable, Equatable, ExpressibleByStringLiteral {
    var name: String?

    init(_ name: String?) { self.name = name }
    init(stringLiteral value: String) { self.name = value }

    private enum CodingKeys: String, CodingKey { case name }

    init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let plain = try? single.decode(String.self) {
            name = plain
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}

/// Port of tripPreview.html's itinerary activity shape exactly
/// (`{name, type}`) — `type` is one of newTrip.html's activity category
/// names ("Sightseeing", "Dining", "Beach", ...), used to pick the
/// matching activity_*.png icon.
struct TripActivity: Codable, Sendable, Equatable {
    var name: String
    var type: String
}

/// A trip plus who actually owns the underlying row — needed to tell an
/// owner's "Delete" from a member's "Leave" (ported from auth.js's
/// `_ownerId` tag on the cached trip object).
struct OwnedTrip: Sendable, Identifiable {
    var id: String { trip.id }
    let trip: Trip
    let ownerId: UUID
}
