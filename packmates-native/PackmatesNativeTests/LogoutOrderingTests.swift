import Testing
@testable import PackmatesNative
import Supabase

/// Phase 1 Milestone 3: proves AuthService.logout() actually awaits the
/// real signOut() to completion — the exact bug class fixed in the web
/// app's auth.js (fire-and-forget sign-out + immediate navigation could
/// abandon the in-flight Keychain clear, so the next launch silently
/// resurrected the "signed out" session).
///
/// Structured as two tests meant to run in SEPARATE `xcodebuild test`
/// processes, same technique as SessionPersistenceTests:
/// 1. `signInThenLogout` signs in, confirms a session exists, calls
///    `authService.logout()`, and confirms the session is gone — all
///    within one process (proves the await ordering within a single run).
/// 2. `sessionStaysGoneInANewProcess` (run alone, afterward) confirms a
///    FRESH process also finds no session — proves the clear reached
///    Keychain for real, not just in-memory state in the first process.
@Suite("Logout ordering (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct LogoutOrderingTests {
    @Test("logout() awaits signOut() to completion — session is gone immediately after, same process")
    func signInThenLogout() async throws {
        /* The test bundle is hosted by the app, so it shares the app's
           Keychain: whoever is signed in on this simulator gets signed out
           by the logout() below. That is fine for the dev test account and
           not fine for a person using the simulator, so put a human's
           session back afterwards. Only theirs — leaving the test
           account's session cleared is what `sessionStaysGoneInANewProcess`
           checks for in the next process. */
        let existing = try? await supabase.auth.session
        let human = existing?.user.email == SupabaseConnectivityTests.testEmail ? nil : existing

        let auth = AuthService()
        let loginOutcome = await auth.login(
            email: SupabaseConnectivityTests.testEmail,
            password: SupabaseConnectivityTests.testPassword
        )
        #expect(loginOutcome == .success)

        // `try?`, so a failure here can't skip the restore below.
        let sessionBefore = try? await supabase.auth.session
        #expect(sessionBefore?.user.email == SupabaseConnectivityTests.testEmail)

        await auth.logout()

        await #expect(throws: (any Error).self) {
            _ = try await supabase.auth.session
        }

        if let human {
            _ = try? await supabase.auth.setSession(
                accessToken: human.accessToken, refreshToken: human.refreshToken
            )
        }
    }

    @Test("a NEW process also finds no session after a prior process's logout()")
    func sessionStaysGoneInANewProcess() async throws {
        await #expect(throws: (any Error).self) {
            _ = try await supabase.auth.session
        }
    }
}
