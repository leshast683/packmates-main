import Testing
@testable import PackmatesNative

/// Phase 1 Milestone 6: the request half of password reset against the
/// real Supabase project. There's no native screen for the actual
/// reset-password step — the email link lands on packmatesai.com/reset.html,
/// a pure web flow, per the approved plan.
@Suite("Password reset request (live)")
struct PasswordResetTests {
    @Test("requesting a reset for a real account succeeds without throwing")
    func sendResetSucceeds() async throws {
        let auth = AuthService()
        try await auth.sendPasswordReset(email: SupabaseConnectivityTests.testEmail)
    }
}
