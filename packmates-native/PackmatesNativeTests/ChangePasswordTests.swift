import Testing
@testable import PackmatesNative

/// Changes the shared dev test account's password temporarily, then
/// restores it — serialized and alone (not `.serialized` with other suites
/// sharing this account mid-change) so no other test observes the
/// intermediate password. Restoration happens even if an assertion fails
/// partway through, since #expect doesn't unwind the function.
@Suite("Change password (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct ChangePasswordTests {
    @Test("change password succeeds, new password logs in, then restores the original")
    func changeThenRestore() async throws {
        let auth = AuthService()
        let email = SupabaseConnectivityTests.testEmail
        let originalPassword = SupabaseConnectivityTests.testPassword
        let tempPassword = "TempPmNativeDev#9999!"

        let changeOutcome = await auth.changePassword(currentPassword: originalPassword, newPassword: tempPassword, email: email)
        #expect(changeOutcome == .success)

        let loginWithNew = await auth.login(email: email, password: tempPassword)
        #expect(loginWithNew == .success)

        // Always attempt to restore, regardless of the assertions above.
        let restoreOutcome = await auth.changePassword(currentPassword: tempPassword, newPassword: originalPassword, email: email)
        #expect(restoreOutcome == .success)

        let loginWithOriginal = await auth.login(email: email, password: originalPassword)
        #expect(loginWithOriginal == .success)
    }

    @Test("rejects a new password under 8 characters without hitting the network")
    func rejectsShortPassword() async throws {
        let auth = AuthService()
        let outcome = await auth.changePassword(currentPassword: "whatever", newPassword: "short", email: "x@y.com")
        #expect(outcome == .failure("New password must be at least 8 characters."))
    }
}
