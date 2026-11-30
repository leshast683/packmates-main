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
    /// Always empty in the current app — vestigial field kept only for
    /// round-trip fidelity with existing trips saved by the web app.
    var activities: [String]
    var notes: String?
    var airline: String?
    var inviteCode: String?
    var weatherTags: [String]
    var createdAt: String?
    var ownerEmail: String?
    var imageUrl: String?
}

/// A trip plus who actually owns the underlying row — needed to tell an
/// owner's "Delete" from a member's "Leave" (ported from auth.js's
/// `_ownerId` tag on the cached trip object).
struct OwnedTrip: Sendable, Identifiable {
    var id: String { trip.id }
    let trip: Trip
    let ownerId: UUID
}
