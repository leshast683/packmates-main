import Testing
@testable import PackmatesNative
import Foundation

@MainActor
@Suite("NewTripViewModel (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct NewTripViewModelTests {
    @Test("save() creates a real trip + empty packing_state row, then cleans up")
    func saveCreatesTripAndEmptyPackState() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let viewModel = NewTripViewModel()
        viewModel.destination = "Lisbon"
        viewModel.selectedDestinationCountry = "Portugal"
        viewModel.travelers = 3
        viewModel.selectedActivities = [.citySightseeing, .dining]
        viewModel.notes = "integration test trip"

        let saved = await viewModel.save()
        #expect(saved == true)

        let tripRepo = TripRepository()
        let trips = try await tripRepo.fetchTrips()
        guard let created = trips.first(where: { $0.trip.destination == "Lisbon" && $0.trip.notes == "integration test trip" }) else {
            Issue.record("Saved trip not found via fetchTrips()")
            return
        }
        #expect(created.trip.travelers == 3)
        #expect(Set(created.trip.activityCategories) == ["City Sightseeing", "Dining"])
        #expect(created.trip.destinationCountry == "Portugal")

        // packingStateRepository.save() inside save() is debounced 2s —
        // wait past that before checking (detailed read/write correctness
        // is covered by DataLayerTests; this just confirms save() actually
        // initializes packing_state for the new trip).
        try await Task.sleep(for: .seconds(3))
        let packRepo = PackingStateRepository()
        let state = try await packRepo.fetch(tripId: created.trip.id, userId: userId)
        #expect(state.itemState.isEmpty)
        #expect(state.dismissed.isEmpty)

        try await tripRepo.deleteOrLeaveTrip(created.trip.id, currentUserId: userId)
    }
}
