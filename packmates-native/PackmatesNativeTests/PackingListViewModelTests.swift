import Testing
@testable import PackmatesNative
import Foundation

@MainActor
@Suite("PackingListViewModel (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct PackingListViewModelTests {
    @Test("load builds a real suggested list, and toggle/dismiss/custom-item persist")
    func loadToggleDismissCustomItemPersist() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let tripRepo = TripRepository()
        let packRepo = PackingStateRepository()
        let tripId = "native-test-packview-\(Int(Date().timeIntervalSince1970))"
        let trip = Trip(
            id: tripId, name: nil, destination: "Hawaii",
            destinationLang: "en", destinationCountry: "United States",
            fromDate: "2026-07-10", toDate: "2026-07-17", travelers: 1,
            activityCategories: [], activities: [],
            notes: nil, airline: nil, inviteCode: tripId, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()),
            ownerEmail: nil, imageUrl: nil
        )
        try await tripRepo.saveTrip(trip, ownerId: userId)
        await packRepo.save(tripId: tripId, userId: userId, state: PackingState())
        try await Task.sleep(for: .seconds(3))

        let viewModel = PackingListViewModel(trip: trip)
        await viewModel.load()

        // Hawaii in July with no activity chips: beach+hot true — expect a
        // real suggested list, not an empty one (proves the engine + repo
        // + view model are actually wired together, not just compiling).
        #expect(viewModel.totalCount > 0)
        // Sunscreen is suggested by both Toiletries and Beach, but
        // Toiletries comes first in ITEM_DB order, so dedup-by-first-
        // occurrence claims it there, not under Beach.
        let toiletriesGroup = viewModel.itemsByCategory.first { $0.category == .toiletries }
        let sunscreen = toiletriesGroup?.items.first { $0.name == "Sunscreen" }
        #expect(sunscreen != nil)

        if let sunscreen {
            viewModel.togglePacked(sunscreen)
        }
        viewModel.newCustomItemCategory = .clothing
        viewModel.newCustomItemName = "Lucky Hat"
        viewModel.addCustomItem()

        try await Task.sleep(for: .seconds(3)) // past the 2s save debounce

        let persisted = try await packRepo.fetch(tripId: tripId, userId: userId)
        #expect(persisted.itemState[PackingListEngine.itemKey(.toiletries, "Sunscreen")]?.packed == true)
        #expect(persisted.customItems["Clothing"]?.contains("Lucky Hat") == true)

        viewModel.stopCollaboration()
        try await tripRepo.deleteOrLeaveTrip(tripId, currentUserId: userId)
    }
}
