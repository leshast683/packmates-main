import Testing
@testable import PackmatesNative
import Foundation
import Supabase

/// Uses a disposable throwaway account created just for this test, NEVER
/// the shared dev test account the rest of the suite depends on.
///
/// Titled "(live)" since it was written but, unlike the fifteen other live
/// suites, it was missing the gate that title implies — so a plain
/// `xcodebuild test` registered and deleted a real account in the
/// production project, and its `logout()` below cleared the Keychain the
/// Simulator's app shares, signing out whoever was using it. That is how a
/// green test run kept logging the simulator out.
@Suite("Delete account (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct DeleteAccountTests {
    @Test("deleting a throwaway account succeeds and its session is gone afterward")
    func deleteThrowawayAccount() async throws {
        // Shared Keychain, so put back a session this test didn't create.
        let human = try? await supabase.auth.session

        let auth = AuthService()
        let email = "native-dev-throwaway-\(Int(Date().timeIntervalSince1970))@packmatesai.com"
        let password = "ThrowawayPmNative#123!"

        let registerOutcome = await auth.register(name: "Throwaway", email: email, password: password, gender: "nonbinary", language: "en")
        #expect(registerOutcome == .success) // confirm-email is OFF on this project, so a session exists immediately

        let deleteOutcome = await auth.deleteAccount()
        #expect(deleteOutcome == .success)

        // deleteAccount() doesn't sign out locally (that's the caller's
        // job) — do it explicitly so this deleted user's now-invalid
        // session doesn't linger in Keychain and confuse whatever test or
        // app launch runs next (sessions persist across process
        // boundaries, confirmed by SessionPersistenceTests).
        await auth.logout()

        let loginAfterDelete = await auth.login(email: email, password: password)
        if case .failure = loginAfterDelete {} else {
            Issue.record("Expected login to fail after account deletion")
        }

        if let human {
            _ = try? await supabase.auth.setSession(
                accessToken: human.accessToken, refreshToken: human.refreshToken
            )
        }
    }
}
