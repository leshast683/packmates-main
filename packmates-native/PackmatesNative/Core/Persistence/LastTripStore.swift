import Foundation

/// Port of auth.js's `currentTrip` localStorage concept — whichever trip
/// was last opened becomes the one the Packing tab, the dashboard hero
/// card, and the dashboard progress/weather cards all resume. Per-user
/// key since the Simulator/device can hold sessions for more than one
/// account across app relaunches.
enum LastTripStore {
    private static func key(userId: UUID) -> String { "pm_last_trip_\(userId.uuidString)" }

    static func get(userId: UUID) -> String? {
        UserDefaults.standard.string(forKey: key(userId: userId))
    }

    static func set(_ tripId: String, userId: UUID) {
        UserDefaults.standard.set(tripId, forKey: key(userId: userId))
    }
}
