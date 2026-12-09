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

    /// Forgets the saved trip when it no longer exists. Without this a
    /// deleted trip stayed the Packing tab's resumed trip and the Home
    /// hero's current trip until the app was restarted.
    static func clear(userId: UUID) {
        UserDefaults.standard.removeObject(forKey: key(userId: userId))
    }
}

/// What the packing list last counted as this trip's suggested total.
///
/// Mirrors web, where packing-list.js writes `suggestedTotal` into
/// `pm_pack_<tripId>` and profile.html simply reads it back rather than
/// recomputing. Recomputing is what made Profile disagree: it used the
/// viewer's own gender instead of the trip's resolved one, and it could
/// run before anything had fetched the live forecast — so a trip the
/// packing list called 92 showed as 90 under "Recent Packing Lists".
enum SuggestedTotalStore {
    private static func key(_ tripId: String) -> String { "pm_pack_total_\(tripId)" }

    static func get(tripId: String) -> Int? {
        let value = UserDefaults.standard.integer(forKey: key(tripId))
        return value > 0 ? value : nil
    }

    static func set(_ total: Int, tripId: String) {
        guard total > 0, get(tripId: tripId) != total else { return }
        UserDefaults.standard.set(total, forKey: key(tripId))
        NotificationCenter.default.post(name: .suggestedTotalDidChange, object: nil)
    }
}
