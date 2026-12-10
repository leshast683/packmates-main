import Testing
@testable import PackmatesNative

/// Phase 1 Milestone 2 (session persistence): proves the Keychain-backed
/// session survives a real process boundary, not just an in-memory object
/// living across two calls in the same process. Run this test ALONE in its
/// own `xcodebuild test -only-testing:...` invocation, after some other
/// test run (e.g. AuthServiceBehaviorTests) has already called
/// `supabase.auth.signIn` in a prior, separate process — a fresh process
/// reading back a valid session with zero sign-in calls of its own is
/// exactly equivalent to killing and relaunching the app.
@Suite("Session persistence across process restart (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct SessionPersistenceTests {
    @Test("a session signed in by a PRIOR process is restored from Keychain, with no sign-in call in this process")
    func sessionRestoredFromKeychainAfterProcessRestart() async throws {
        let session = try await supabase.auth.session
        #expect(session.user.email == SupabaseConnectivityTests.testEmail)
    }
}
