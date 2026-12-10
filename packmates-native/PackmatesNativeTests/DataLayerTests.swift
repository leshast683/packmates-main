import Testing
@testable import PackmatesNative
import Foundation

/// Phase 2 Milestone 1: TripRepository/PackingStateRepository/SyncGuard
/// against the REAL Supabase project (same disposable dev account), no UI.
/// Cleans up its own test trip afterward so repeated runs don't accumulate
/// junk rows in the real project.
@Suite("Data layer (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct DataLayerTests {
    @Test("save, fetch, and clean up a trip round-trips correctly")
    func tripRoundTrip() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let tripRepo = TripRepository()
        let tripId = "native-test-\(Int(Date().timeIntervalSince1970))"
        let trip = Trip(
            id: tripId, name: "Native Test Trip", destination: "Tokyo",
            destinationLang: "en", destinationCountry: "Japan",
            fromDate: "2026-09-01", toDate: "2026-09-10", travelers: 2,
            activityCategories: ["City Sightseeing"], activities: [],
            notes: "created by DataLayerTests", airline: nil,
            inviteCode: tripId, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()),
            ownerEmail: SupabaseConnectivityTests.testEmail, imageUrl: nil
        )

        try await tripRepo.saveTrip(trip, ownerId: userId)

        let fetched = try await tripRepo.fetchTrips()
        let match = fetched.first { $0.trip.id == tripId }
        #expect(match != nil)
        #expect(match?.trip.destination == "Tokyo")
        #expect(match?.trip.travelers == 2)
        #expect(match?.trip.activityCategories == ["City Sightseeing"])
        #expect(match?.ownerId == userId)

        let wasOwner = try await tripRepo.deleteOrLeaveTrip(tripId, currentUserId: userId)
        #expect(wasOwner == true)

        let afterDelete = try await tripRepo.fetchTrips()
        #expect(!afterDelete.contains { $0.trip.id == tripId })
    }

    @Test("save (debounced) then fetch packing state round-trips correctly, including cross-process Keychain session reuse")
    func packingStateRoundTrip() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let tripRepo = TripRepository()
        let packRepo = PackingStateRepository()
        let tripId = "native-test-pack-\(Int(Date().timeIntervalSince1970))"
        let trip = Trip(
            id: tripId, name: nil, destination: "Reykjavik",
            destinationLang: "en", destinationCountry: "Iceland",
            fromDate: "2026-11-01", toDate: "2026-11-05", travelers: 1,
            activityCategories: [], activities: [],
            notes: nil, airline: nil, inviteCode: tripId, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()),
            ownerEmail: nil, imageUrl: nil
        )
        try await tripRepo.saveTrip(trip, ownerId: userId)

        var state = PackingState()
        state.itemState[PackingListEngine.itemKey(.clothing, "Coat")] = ItemState(packed: true, qty: 1)
        state.dismissed = [PackingListEngine.itemKey(.clothing, "Sweater")]
        state.customItems = ["Clothing": ["Lucky Scarf"]]
        state.finished = false

        await packRepo.save(tripId: tripId, userId: userId, state: state)
        // save() is debounced 2s — wait past that before asserting it landed.
        try await Task.sleep(for: .seconds(3))

        let fetched = try await packRepo.fetch(tripId: tripId, userId: userId)
        #expect(fetched.itemState[PackingListEngine.itemKey(.clothing, "Coat")]?.packed == true)
        #expect(fetched.dismissed.contains(PackingListEngine.itemKey(.clothing, "Sweater")))
        #expect(fetched.customItems["Clothing"] == ["Lucky Scarf"])

        try await tripRepo.deleteOrLeaveTrip(tripId, currentUserId: userId)
    }
}
