import Testing
@testable import PackmatesNative
import Foundation

/// Phase 1 Milestone 2: exercises AuthService against the REAL Supabase
/// project (same disposable dev account as SupabaseConnectivityTests) to
/// prove the anti-enumeration and EMAIL_NOT_CONFIRMED behavior actually
/// works, not just that it compiles.
@Suite("AuthService behavior (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct AuthServiceBehaviorTests {
    static let existingEmail = SupabaseConnectivityTests.testEmail
    static let existingPassword = SupabaseConnectivityTests.testPassword

    @Test("registering an already-registered email doesn't reveal that fact")
    func registerExistingEmailAntiEnumeration() async throws {
        let auth = AuthService()
        // Ensure the account exists before probing it.
        _ = await auth.login(email: Self.existingEmail, password: Self.existingPassword)

        let outcome = await auth.register(
            name: "Probe",
            email: Self.existingEmail,
            password: "SomeOtherPassword123!",
            gender: "nonbinary",
            language: "en"
        )

        // Must look like a normal signup response (success or
        // needs-confirmation), never an explicit "already exists" failure —
        // that would let anyone test arbitrary emails to see which have
        // accounts.
        switch outcome {
        case .success, .needsEmailConfirmation:
            break
        case .failure(let message):
            Issue.record("Expected anti-enumeration response, got failure: \(message)")
        }
    }

    @Test("login with wrong password returns the legacy-account nudge, not a raw error")
    func loginWrongPasswordShowsNudge() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: Self.existingEmail, password: "definitely-wrong-password")

        guard case .failure(let message) = outcome else {
            Issue.record("Expected a failure outcome for wrong password")
            return
        }
        #expect(message == AuthService.invalidCredentialsNudge)
    }

    @Test("login with correct credentials succeeds")
    func loginCorrectCredentialsSucceeds() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: Self.existingEmail, password: Self.existingPassword)
        #expect(outcome == .success)
    }

    @Test("register validates required fields before hitting the network")
    func registerValidatesFieldsLocally() async throws {
        let auth = AuthService()

        let noName = await auth.register(name: "", email: "x@y.com", password: "123456", gender: "male", language: nil)
        #expect(noName == .failure("Please enter your name."))

        let badEmail = await auth.register(name: "A", email: "not-an-email", password: "123456", gender: "male", language: nil)
        #expect(badEmail == .failure("Please enter a valid email."))

        let shortPw = await auth.register(name: "A", email: "x@y.com", password: "123", gender: "male", language: nil)
        #expect(shortPw == .failure("Password must be at least 6 characters."))

        let noGender = await auth.register(name: "A", email: "x@y.com", password: "123456", gender: "", language: nil)
        #expect(noGender == .failure("Please select your gender."))
    }
}
