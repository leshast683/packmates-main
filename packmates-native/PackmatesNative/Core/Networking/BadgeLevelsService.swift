import Foundation

/// Port of lib/badge-levels.js's getTotalItemsPacked()/getBadgeTier() —
/// lifetime items packed across EVERY trip, counted once per item the
/// moment it's checked off (not quantity-weighted).
///
/// The web app reads this from its localStorage trip/packing-state cache;
/// this actor queries the real repositories instead (same semantics, no
/// local cache layer exists in this app's architecture — see
/// ProfileRepository's doc comment for the same point).
actor BadgeLevelsService {
    private let tripRepository = TripRepository()
    private let packingStateRepository = PackingStateRepository()

    func totalItemsPacked(userId: UUID) async -> Int {
        let trips = (try? await tripRepository.fetchTrips()) ?? []
        var total = 0
        for owned in trips {
            if let state = try? await packingStateRepository.fetch(tripId: owned.trip.id, userId: userId) {
                total += state.itemState.values.filter(\.packed).count
            }
        }
        return total
    }

    func currentTier(userId: UUID) async -> BadgeTier {
        BadgeLevels.tier(for: await totalItemsPacked(userId: userId))
    }
}
