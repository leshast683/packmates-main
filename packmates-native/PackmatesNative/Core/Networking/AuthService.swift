import AuthenticationServices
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

    /// Shown when Supabase rejects the Apple token. The overwhelmingly
    /// likely cause is the one piece of this that lives outside the repo:
    /// Apple has to be enabled as a provider in the Supabase dashboard with
    /// com.packmatesai.app in its Client IDs. Said plainly rather than as
    /// "something went wrong", because that is the sentence that tells
    /// whoever sees it what to do.
    static let appleProviderUnavailable =
        "Apple sign-in isn't available yet. Please use your email and password for now."

    /// The friendly message, plus the real reason on a Debug build.
    ///
    /// Both social flows fail for configuration reasons that live in the
    /// Supabase dashboard, not in this repo — an audience the project
    /// doesn't accept, a redirect it hasn't been told about. "Isn't
    /// available yet" is the right thing to tell a user and exactly the
    /// wrong thing to tell whoever is setting it up, who then has to go
    /// digging in error_logs to find out which of the two it was. Release
    /// builds are unchanged.
    static func diagnostic(_ friendly: String, _ error: Error) -> String {
        #if DEBUG
        return friendly + "\n\n[debug] " + ErrorLogService.describe(error)
        #else
        return friendly
        #endif
    }

    /// Where Google sends the browser back to. The scheme is the one the
    /// Capacitor build registered and this app inherits; only this app can
    /// answer it, which is what makes it safe to carry a session.
    ///
    /// It has to be in Supabase's Redirect URLs allow-list. If it isn't,
    /// Supabase quietly sends the browser to the project's Site URL
    /// instead — the person signs in successfully on the website and the
    /// app never hears about it, which looks like "nothing happened".
    /// Hence the message below naming the actual cause.
    static let oauthRedirect = URL(string: "packmatesai://auth-callback")!

    static let googleProviderUnavailable =
        "Google sign-in isn't available yet. Please use your email and password for now."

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
                /* Same report auth.js makes on a failed web login. Only
                   for a genuinely wrong credential — not for an
                   unconfirmed email, and not for a network error, neither
                   of which says anything about someone guessing. */
                SecurityEventService.shared.reportLoginFailed(email: normEmail)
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
    // MARK: - Sign in with Apple

    /// Exchanges an Apple ID token for a Supabase session.
    ///
    /// Apple hands over the person's name exactly once — on the very first
    /// authorization, in the credential rather than in the token — so if it
    /// is there and the profile row doesn't have one yet, it is written
    /// immediately. There is no second chance at it.
    @MainActor
    func signInWithApple(using service: AppleSignInService) async -> AuthOutcome {
        let credential: ASAuthorizationAppleIDCredential
        do {
            credential = try await service.signIn()
        } catch AppleSignInService.AppleSignInError.cancelled {
            // Backing out of the sheet is not an error to report back.
            return .failure("")
        } catch AppleSignInService.AppleSignInError.noAppleAccount {
            return .failure("Sign in to your Apple Account in Settings first, then try again.")
        } catch {
            return .failure("Apple sign-in didn't complete. Please try again.")
        }

        guard let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8),
              let nonce = service.nonceForExchange else {
            return .failure("Apple sign-in didn't complete. Please try again.")
        }

        do {
            try await supabase.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce)
            )
        } catch {
            ErrorLogService.shared.report(error, page: "Auth.signInWithApple")
            return .failure(Self.diagnostic(Self.appleProviderUnavailable, error))
        }

        await Self.backfillAppleName(credential.fullName)
        return .success
    }

    /// Only ever fills a blank. A returning Apple user gets no name from
    /// Apple at all, and someone who has since edited their name in
    /// Profile should keep it.
    @MainActor
    private static func backfillAppleName(_ components: PersonNameComponents?) async {
        guard let components else { return }
        let name = [components.givenName, components.familyName]
            .compactMap { $0 }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty,
              let userId = try? await supabase.auth.session.user.id,
              let existing = try? await ProfileRepository().fetch(userId: userId),
              (existing.name ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        else { return }

        var updated = existing
        updated.name = name
        try? await ProfileRepository().save(userId: userId, profile: updated)
    }

    // MARK: - Sign in with Google

    /// Reuses the Google client already configured on the Supabase project
    /// for the website — the same one /auth/v1/authorize?provider=google
    /// redirects to — rather than needing a separate iOS OAuth client.
    /// There is no Google SDK here and no second client id to keep in step.
    ///
    /// supabase-swift drives the ASWebAuthenticationSession and the PKCE
    /// exchange itself; all this adds is the redirect, the cancellation
    /// behaviour and a failure message worth reading.
    @MainActor
    func signInWithGoogle() async -> AuthOutcome {
        do {
            try await supabase.auth.signInWithOAuth(
                provider: .google,
                redirectTo: Self.oauthRedirect
            ) { session in
                // Shares Safari's cookies, so someone already signed in to
                // Google taps once instead of typing a password.
                session.prefersEphemeralWebBrowserSession = false
            }
            return .success
        } catch {
            // Dismissing the browser sheet is a decision, not a failure.
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                return .failure("")
            }
            ErrorLogService.shared.report(error, page: "Auth.signInWithGoogle")
            return .failure(Self.diagnostic(Self.googleProviderUnavailable, error))
        }
    }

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

    // MARK: - Change password

    /// Port of Auth.changePassword(): re-authenticates with the current
    /// password first (the only way to verify it, since Supabase has no
    /// separate "verify current password" call), then updates to the new
    /// one. 8-char minimum is enforced at the UI layer in the web app
    /// (profile.html), replicated here for the same UX.
    func changePassword(currentPassword: String, newPassword: String, email: String) async -> AuthOutcome {
        guard newPassword.count >= 8 else {
            return .failure("New password must be at least 8 characters.")
        }
        do {
            _ = try await supabase.auth.signIn(email: email, password: currentPassword)
        } catch {
            return .failure("Current password is incorrect.")
        }
        do {
            try await supabase.auth.update(user: UserAttributes(password: newPassword))
            return .success
        } catch let error as AuthError {
            return .failure(error.errorDescription ?? "Couldn't update your password. Please try again.")
        } catch {
            return .failure("Connection error. Please check your internet and try again.")
        }
    }

    // MARK: - Delete account

    /// Calls the existing `/api/delete-account` endpoint unchanged — it
    /// already handles ownership transfer for shared trips, cascading
    /// deletes, and the Supabase Admin-API auth-user deletion server-side.
    /// This just makes the authenticated HTTP call; local cleanup (sign-out,
    /// clearing any cached state) is the caller's responsibility afterward.
    func deleteAccount() async -> AuthOutcome {
        guard let session = try? await supabase.auth.session else {
            return .failure("Not logged in.")
        }
        var request = URLRequest(url: URL(string: "https://packmatesai.com/api/delete-account")!)
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return .failure("Couldn't delete your account. Please try again.")
            }
            return .success
        } catch {
            return .failure("Connection error. Please check your internet and try again.")
        }
    }
}
