import Testing
@testable import PackmatesNative
import Foundation

@Suite("BadgeLevelsService (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct BadgeLevelsServiceTests {
    @Test("totalItemsPacked sums packed items across all trips, counted once each")
    func totalItemsPackedSumsAcrossTrips() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let badges = BadgeLevelsService()
        let before = await badges.totalItemsPacked(userId: userId)

        let tripRepo = TripRepository()
        let packRepo = PackingStateRepository()
        let tripId = "native-test-badge-\(Int(Date().timeIntervalSince1970))"
        let trip = Trip(
            id: tripId, name: nil, destination: "Nowhere",
            destinationLang: "en", destinationCountry: "United States",
            fromDate: "2026-08-01", toDate: "2026-08-05", travelers: 1,
            activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: tripId, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()), ownerEmail: nil, imageUrl: nil
        )
        try await tripRepo.saveTrip(trip, ownerId: userId)

        var state = PackingState()
        state.itemState[PackingListEngine.itemKey(.essentials, "Passport")] = ItemState(packed: true, qty: 1)
        state.itemState[PackingListEngine.itemKey(.essentials, "ID")] = ItemState(packed: true, qty: 1)
        state.itemState[PackingListEngine.itemKey(.essentials, "Cash")] = ItemState(packed: false, qty: 1)
        await packRepo.save(tripId: tripId, userId: userId, state: state)
        try await Task.sleep(for: .seconds(3))

        let after = await badges.totalItemsPacked(userId: userId)
        #expect(after == before + 2) // only the 2 packed==true items count

        try await tripRepo.deleteOrLeaveTrip(tripId, currentUserId: userId)
    }
}
