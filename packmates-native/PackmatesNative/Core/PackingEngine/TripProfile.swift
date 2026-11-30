import Foundation

/// Mirrors the loose string comparisons in lib/packing-items.js's
/// `suggest(p, g)` predicates (`g === 'male'`, `g !== 'male'`, etc.) — kept
/// as a plain String, not a closed enum, so an empty/unset gender behaves
/// exactly like JS's `undefined`/`null` (not equal to "male" or "female").
typealias Gender = String

/// Port of buildTripProfile()'s return value in lib/packing-items.js.
struct TripProfile: Sendable {
    var hot = false
    var cold = false
    var snowy = false
    var rainy = false
    var windy = false
    var beach = false
    var ski = false
    var hiking = false
    var camping = false
    var swimming = false
    var gym = false
    var business = false
    var nightOut = false
    var baby = false
    var themePark = false
    var festival = false
    var roadTrip = false
    var citySightseeing = false
    var dining = false
    var cruise = false
    var isInternational = false
    var springAllergy = false
    var sarongDest = false
}
