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

/// Both halves of "X of Y packed", as the packing list last counted them.
///
/// Mirrors web, where packing-list.js writes `suggestedTotal` into
/// `pm_pack_<tripId>` and profile.html simply reads it back rather than
/// recomputing. Recomputing is what made Profile disagree: it used the
/// viewer's own gender instead of the trip's resolved one, and it could
/// run before anything had fetched the live forecast — so a trip the
/// packing list called 92 showed as 90 under "Recent Packing Lists".
///
/// `packed` is here for a second reason. Every other screen counted it as
/// "every entry in itemState that is packed", while the packing list
/// counts "every SUGGESTED item that is packed" — and those are not the
/// same set. Pack something off the AI shelf (deliberately excluded from
/// the total), or edit a trip so an item you had already packed is no
/// longer suggested, and the dashboard ring and the Profile row start
/// reporting a bigger number than the packing list for the same trip.
/// Nothing guarantees packed ≤ total that way; "92 of 89" is reachable.
/// One writer owns both numbers now, and they are counted over the same
/// set of keys.
enum SuggestedTotalStore {
    private static func totalKey(_ tripId: String) -> String { "pm_pack_total_\(tripId)" }
    private static func packedKey(_ tripId: String) -> String { "pm_pack_packed_\(tripId)" }

    static func get(tripId: String) -> Int? {
        let value = UserDefaults.standard.integer(forKey: totalKey(tripId))
        return value > 0 ? value : nil
    }

    /// nil when this trip's list has never been opened. Zero is a real
    /// answer — nothing packed yet — so presence is checked rather than
    /// leaning on `integer(forKey:)`, which returns 0 for a missing key.
    static func getPacked(tripId: String) -> Int? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: packedKey(tripId)) != nil else { return nil }
        return defaults.integer(forKey: packedKey(tripId))
    }

    static func set(total: Int, packed: Int, tripId: String) {
        let defaults = UserDefaults.standard
        /* Only the total is broadcast. Packed changes on every tap, and
           waking Profile up to re-read itself that often would be a lot of
           work to show a number the screens already refresh on
           packingStateDidChange. */
        if total > 0, get(tripId: tripId) != total {
            defaults.set(total, forKey: totalKey(tripId))
            NotificationCenter.default.post(name: .suggestedTotalDidChange, object: nil)
        }
        defaults.set(packed, forKey: packedKey(tripId))
    }
}
