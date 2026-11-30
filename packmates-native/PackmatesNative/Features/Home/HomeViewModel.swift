import Foundation
import Supabase

@MainActor
@Observable
final class HomeViewModel {
    private(set) var trips: [OwnedTrip] = []
    private(set) var isLoading = false
    var errorMessage: String?

    private let tripRepository = TripRepository()

    func loadTrips() async {
        isLoading = true
        defer { isLoading = false }
        do {
            trips = try await tripRepository.fetchTrips()
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load your trips. Pull to refresh to try again."
        }
    }

    /// Returns true if the caller owned the trip (it's fully gone for
    /// everyone) vs. just left it (still exists for the owner/other
    /// members) — mirrors TripRepository.deleteOrLeaveTrip()'s result.
    @discardableResult
    func deleteOrLeaveTrip(_ trip: OwnedTrip) async -> Bool {
        do {
            guard let userId = try? await supabase.auth.session.user.id else { return false }
            let wasOwner = try await tripRepository.deleteOrLeaveTrip(trip.id, currentUserId: userId)
            trips.removeAll { $0.id == trip.id }
            return wasOwner
        } catch {
            errorMessage = "Couldn't remove this trip. Please try again."
            return false
        }
    }
}
