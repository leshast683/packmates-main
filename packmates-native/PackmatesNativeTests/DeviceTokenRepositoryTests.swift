import Testing
@testable import PackmatesNative
import Foundation

/// Live test against the real `device_tokens` table. This is the one
/// piece of Phase 7 that CAN be verified without a physical device —
/// actual APNs/FCM delivery still needs on-device testing (push doesn't
/// work in Simulator), but the upsert-by-token write path is pure
/// Supabase/PostgREST and fully testable here.
@Suite("DeviceTokenRepository (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct DeviceTokenRepositoryTests {
    private struct DeviceTokenRow: Decodable {
        let userId: UUID
        let token: String
        let platform: String
        enum CodingKeys: String, CodingKey {
            case userId = "user_id", token, platform
        }
    }

    @Test("register() upserts a row reachable by the owning user, keyed by token alone")
    func registerUpsertsRowForOwner() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let token = "native-test-token-\(UUID().uuidString)"
        defer {
            Task { _ = try? await supabase.from("device_tokens").delete().eq("token", value: token).execute() }
        }

        try await DeviceTokenRepository().register(token: token, userId: userId)

        let rows: [DeviceTokenRow] = try await supabase
            .from("device_tokens")
            .select("user_id, token, platform")
            .eq("token", value: token)
            .execute()
            .value
        #expect(rows.count == 1)
        #expect(rows.first?.userId == userId)
        #expect(rows.first?.platform == "ios")
    }

    @Test("re-registering the same token is a no-op upsert, not a duplicate row")
    func reregisterSameTokenStaysSingleRow() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let token = "native-test-token-\(UUID().uuidString)"
        defer {
            Task { _ = try? await supabase.from("device_tokens").delete().eq("token", value: token).execute() }
        }

        try await DeviceTokenRepository().register(token: token, userId: userId)
        try await DeviceTokenRepository().register(token: token, userId: userId) // simulates a second app launch

        let rows: [DeviceTokenRow] = try await supabase
            .from("device_tokens")
            .select("user_id, token, platform")
            .eq("token", value: token)
            .execute()
            .value
        #expect(rows.count == 1)
    }
}
