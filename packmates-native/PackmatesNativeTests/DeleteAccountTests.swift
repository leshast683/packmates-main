import Testing
@testable import PackmatesNative
import Foundation

/// Uses a disposable throwaway account created just for this test, NEVER
/// the shared dev test account the rest of the suite depends on.
@Suite("Delete account (live)")
struct DeleteAccountTests {
    @Test("deleting a throwaway account succeeds and its session is gone afterward")
    func deleteThrowawayAccount() async throws {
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
        guard case .failure = loginAfterDelete else {
            Issue.record("Expected login to fail after account deletion")
            return
        }
    }
}
