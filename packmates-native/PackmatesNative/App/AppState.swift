import Foundation
import Supabase
import Observation

/// Single root source of truth for "where is the user right now." Per the
/// plan, this is the ONLY place that mutates top-level navigation state —
/// never race an async sign-out/sign-in against a navigation change from
/// somewhere else (the exact bug class the web app's logout fix addressed).
@MainActor
@Observable
final class AppState {
    enum Route {
        case loading
        case loggedOut
        case loggedIn
    }

    private(set) var route: Route = .loading
    let authService = AuthService()

    /// Set before calling `authService.logout()` so the SIGNED_OUT
    /// auth-state event that follows is recognized as expected rather than
    /// treated as an unexpected session expiry.
    private var intentionalSignOut = false

    private var authStateTask: Task<Void, Never>?

    func start() {
        authStateTask = Task {
            for await (event, session) in await supabase.auth.authStateChanges {
                await handleAuthStateChange(event: event, session: session)
            }
        }
    }

    /// Callers must await this before navigating — logout() itself awaits
    /// the real signOut() call to completion, so by the time this returns,
    /// Keychain has actually been cleared (see AuthService.logout()'s doc
    /// comment for why this ordering matters).
    func signOut() async {
        intentionalSignOut = true
        await authService.logout()
    }

    private func handleAuthStateChange(event: AuthChangeEvent, session: Session?) async {
        switch event {
        case .initialSession:
            route = session != nil ? .loggedIn : .loggedOut
            if let userId = session?.user.id {
                await loadLanguage(userId: userId)
                await PushNotificationService.shared.requestAuthorizationAndRegister()
            }
        case .signedIn:
            route = .loggedIn
            if let userId = session?.user.id { await loadLanguage(userId: userId) }
            await PushNotificationService.shared.requestAuthorizationAndRegister()
        case .signedOut:
            route = .loggedOut
            intentionalSignOut = false
        default:
            break
        }
    }

    private func loadLanguage(userId: UUID) async {
        guard let language = try? await ProfileRepository().fetch(userId: userId).language, !language.isEmpty else { return }
        LanguageManager.shared.currentLanguage = language
    }
}
