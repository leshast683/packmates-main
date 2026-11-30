import Foundation
import Supabase

/// Port of auth.js's `Auth.register`/`Auth.login`/`Auth.logout`, minus the
/// legacy-localStorage-account path: that data lives only in each user's
/// old browser/WebView storage and is unreachable from native code, so a
/// failed native login shows a friendly nudge instead (see `.invalidCredentials`
/// case) rather than attempting (and failing) to replicate that check.
actor AuthService {
    enum AuthOutcome: Equatable {
        case success
        /// Supabase created the account but email confirmation is required
        /// before a session exists — same shape for a genuine new signup
        /// and for someone re-submitting an already-registered address
        /// (anti-enumeration, ported verbatim from auth.js's register()).
        case needsEmailConfirmation
        case failure(String)
    }

    static let invalidCredentialsNudge =
        "We couldn't find an account with that email and password. If you created your account on packmatesai.com (or an older version of this app) before, open the website once to activate it, then try again here."

    // MARK: - Register

    func register(name: String, email: String, password: String, gender: String, language: String?) async -> AuthOutcome {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if trimmedName.isEmpty { return .failure("Please enter your name.") }
        if !normEmail.contains("@") { return .failure("Please enter a valid email.") }
        if password.count < 6 { return .failure("Password must be at least 6 characters.") }
        if gender.isEmpty { return .failure("Please select your gender.") }

        var metadata: [String: AnyJSON] = [
            "name": .string(trimmedName),
            "gender": .string(gender)
        ]
        if let language { metadata["language"] = .string(language) }

        do {
            let response = try await supabase.auth.signUp(
                email: normEmail,
                password: password,
                data: metadata,
                redirectTo: URL(string: "https://packmatesai.com/welcome.html")
            )

            switch response {
            case .session:
                // Confirm-email requirement is OFF for this project — the
                // account is immediately usable.
                return .success
            case .user:
                // No session yet. This covers both a genuine new signup
                // awaiting confirmation AND someone re-submitting an
                // already-registered, unconfirmed address — same response
                // shape for both, which is exactly the anti-enumeration
                // property auth.js's register() comment calls out.
                return .needsEmailConfirmation
            }
        } catch let error as AuthError {
            return mapSignUpError(error)
        } catch {
            return .failure("Connection error. Please check your internet and try again.")
        }
    }

    private func mapSignUpError(_ error: AuthError) -> AuthOutcome {
        let msg = error.errorDescription?.lowercased() ?? ""

        if msg.contains("sending") || msg.contains("smtp") {
            return .failure("We couldn't send a confirmation email. Please try again in a few minutes.")
        }
        if msg.contains("rate limit") || msg.contains("too many") {
            return .failure("Too many attempts. Please wait a few minutes and try again.")
        }
        // Account enumeration: responding exactly like a genuine new signup
        // (ported verbatim from auth.js's comment/reasoning).
        if msg.contains("already registered") || msg.contains("already exists") || msg.contains("already been registered") {
            return .needsEmailConfirmation
        }
        return .failure(error.errorDescription ?? "Sign up failed. Please try again.")
    }

    // MARK: - Login

    func login(email: String, password: String) async -> AuthOutcome {
        let normEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        do {
            _ = try await supabase.auth.signIn(email: normEmail, password: password)
            return .success
        } catch let error as AuthError {
            let msg = error.errorDescription?.lowercased() ?? ""

            if msg.contains("email not confirmed") || msg.contains("email_not_confirmed") {
                return .failure("EMAIL_NOT_CONFIRMED")
            }
            if msg.contains("invalid login") || msg.contains("invalid_credentials") {
                return .failure(Self.invalidCredentialsNudge)
            }
            return .failure(error.errorDescription ?? "Login failed. Please try again.")
        } catch {
            return .failure("Connection error. Please check your internet and try again.")
        }
    }

    // MARK: - Logout

    /// Callers MUST await this before navigating away. Firing-and-forgetting
    /// `signOut()` and navigating immediately was a real bug in the web app:
    /// the page unload could abandon the in-flight sign-out before Keychain
    /// was actually cleared, so the next launch silently restored the
    /// "signed out" session. `AppState.intentionalSignOut` must be set
    /// before calling this so the resulting `.signedOut` auth-state event
    /// isn't mistaken for an unexpected session expiry.
    func logout() async {
        try? await supabase.auth.signOut()
    }

    func sendPasswordReset(email: String) async throws {
        let normEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        try await supabase.auth.resetPasswordForEmail(
            normEmail,
            redirectTo: URL(string: "https://packmatesai.com/reset.html")
        )
    }
}
