import Foundation

/// Port of lib/badge-levels.js's getTotalItemsPacked()/getBadgeTier() —
/// lifetime items packed across EVERY trip, counted once per item the
/// moment it's checked off (not quantity-weighted).
///
/// The web app reads this from its localStorage trip/packing-state cache;
/// this actor queries the real repositories instead (same semantics, no
/// local cache layer exists in this app's architecture — see
/// ProfileRepository's doc comment for the same point).
///
/// Counts EVERY packed entry in `itemState`, including items no longer
/// suggested for their trip. That deliberately differs from every "X of Y
/// packed" display, which counts only currently-suggested items — see
/// SuggestedTotalStore for why those had to be pinned down. Decision,
/// 2026-12-28: leave this one alone. The displays answer "how far through
/// this list am I", where an item that isn't on the list can't count. This
/// answers "how much have you ever packed", where it did happen and
/// un-counting it would walk people backwards through tiers they had
/// already been told they'd reached. Both clients agree on this rule, so
/// it isn't drift. Don't "fix" it.
actor BadgeLevelsService {
    private let tripRepository = TripRepository()
    private let packingStateRepository = PackingStateRepository()

    func totalItemsPacked(userId: UUID) async -> Int {
        let trips = (try? await tripRepository.fetchTrips()) ?? []
        var total = 0
        for owned in trips {
            // currentState, not fetch: this runs right after the user
            // packed something, and `fetch` goes to the network — which
            // still holds the pre-edit row until the 2s write debounce
            // fires. The level would move a beat late, or not at all if
            // they kept tapping.
            if let state = await packingStateRepository.currentState(tripId: owned.trip.id, userId: userId) {
                total += state.itemState.values.filter(\.packed).count
            }
        }
        return total
    }

    func currentTier(userId: UUID) async -> BadgeTier {
        BadgeLevels.tier(for: await totalItemsPacked(userId: userId))
    }
}
