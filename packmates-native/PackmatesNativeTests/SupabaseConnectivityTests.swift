import Testing
@testable import PackmatesNative
import Supabase
import Foundation

/// Phase 1 Milestone 1: prove the Supabase networking/auth/RLS plumbing
/// works end-to-end against the REAL project (no mocks) before any
/// Login/Signup UI exists, per the approved native-rewrite plan.
///
/// Uses a disposable, clearly-labeled dev test account created for this
/// purpose. Harmless to leave in the real Supabase project; delete it from
/// Supabase Auth whenever it's no longer needed.
/// Set via the PM_NATIVE_TEST_PASSWORD env var when invoking xcodebuild
/// (the TEST_RUNNER_ prefix forwards it to the test process). Keeps the
/// disposable dev account's password out of git history entirely.
///
/// nil when unset, which disables every live suite. It used to be a
/// `fatalError` instead — that killed the whole test *process*, so running
/// any unrelated test without these credentials produced a macOS crash
/// report rather than a skipped suite.
///
/// Not private: only THIS suite was gated on it, so the fourteen other
/// suites that sign in with the same account failed instead of skipping —
/// thirty-odd red tests that all meant "no password set", which is a very
/// effective way to hide a real failure in the noise. One did hide:
/// WeatherChangeNotificationTests had been pinned to dates that are now in
/// the past.
let pmLiveTestPassword: String? = {
    let pw = ProcessInfo.processInfo.environment["PM_NATIVE_TEST_PASSWORD"]
    return (pw?.isEmpty == false) ? pw : nil
}()

@Suite("Supabase connectivity (live)", .enabled(if: pmLiveTestPassword != nil,
       "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live Supabase tests."))
struct SupabaseConnectivityTests {
    static let testEmail = "native-dev-test@packmatesai.com"

    /// Only read from inside this suite, which doesn't run without it.
    static var testPassword: String { pmLiveTestPassword ?? "" }

    @Test("sign up or sign in, then select own profile row")
    func authenticatedProfileRoundTrip() async throws {
        let session = try await Self.signUpOrSignIn()
        #expect(session.user.email == Self.testEmail)

        struct ProfileRow: Decodable {
            let id: UUID
        }

        let rows: [ProfileRow] = try await supabase
            .from("profiles")
            .select("id")
            .eq("id", value: session.user.id)
            .execute()
            .value

        // A fresh auth user may not have a profiles row yet (that's created
        // by the app's own signup flow, not auth.signUp alone) — zero rows
        // is fine. What matters is that the request reached PostgREST,
        // resolved the schema, evaluated RLS, and came back without a
        // network/config error.
        #expect(rows.count <= 1)
    }

    private static func signUpOrSignIn() async throws -> Session {
        if let session = try? await supabase.auth.signIn(
            email: testEmail,
            password: testPassword
        ) {
            return session
        }
        let response = try await supabase.auth.signUp(
            email: testEmail,
            password: testPassword
        )
        guard let session = response.session else {
            // Email confirmation required before a session exists — sign-in
            // will still fail until confirmed, but signUp itself succeeding
            // already proves the auth round-trip works.
            throw ConnectivityTestError.noSessionAfterSignUp
        }
        return session
    }

    enum ConnectivityTestError: Error {
        case noSessionAfterSignUp
    }
}
