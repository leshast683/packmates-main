import Testing
@testable import PackmatesNative
import Foundation

/// Live tests against the real Supabase project. Fetches the shared dev
/// test account's CURRENT profile first and restores it at the end of
/// every test — other tests/milestones may depend on this account's
/// profile state (e.g. gender affecting icon/suggestion behavior), so nothing
/// here should leave it permanently altered.
@Suite("ProfileRepository (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct ProfileRepositoryTests {
    @Test("save and fetch round-trips every field correctly, then restores original state")
    func saveAndFetchRoundTrip() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let repo = ProfileRepository()
        let original = try await repo.fetch(userId: userId)

        var testProfile = original
        testProfile.bio = "Integration test bio \(Int(Date().timeIntervalSince1970))"
        testProfile.location = "Test City"
        testProfile.discoverable = true
        testProfile.notif.updates = !original.notif.updates
        testProfile.privacy.share = !original.privacy.share
        testProfile.favoriteActivities = ["Hiking", "Beach"]

        try await repo.save(userId: userId, profile: testProfile)
        let fetched = try await repo.fetch(userId: userId)

        #expect(fetched.bio == testProfile.bio)
        #expect(fetched.location == "Test City")
        #expect(fetched.discoverable == true)
        #expect(fetched.notif.updates == testProfile.notif.updates)
        #expect(fetched.privacy.share == testProfile.privacy.share)
        #expect(fetched.favoriteActivities == ["Hiking", "Beach"])

        // Restore, so other tests relying on this account's profile state
        // (e.g. gender-dependent icon/suggestion tests) aren't affected.
        try await repo.save(userId: userId, profile: original)
        let restored = try await repo.fetch(userId: userId)
        #expect(restored.bio == original.bio)
        #expect(restored.discoverable == original.discoverable)
    }
}
