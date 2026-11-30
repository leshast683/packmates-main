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

    /// Set by AuthService.logout() before it calls signOut(), so the
    /// SIGNED_OUT auth-state event that follows is recognized as expected
    /// rather than treated as an unexpected session expiry.
    var intentionalSignOut = false

    private var authStateTask: Task<Void, Never>?

    func start() {
        authStateTask = Task {
            for await (event, session) in await supabase.auth.authStateChanges {
                await handleAuthStateChange(event: event, session: session)
            }
        }
    }

    private func handleAuthStateChange(event: AuthChangeEvent, session: Session?) async {
        switch event {
        case .initialSession:
            route = session != nil ? .loggedIn : .loggedOut
        case .signedIn:
            route = .loggedIn
        case .signedOut:
            route = .loggedOut
            intentionalSignOut = false
        default:
            break
        }
    }
}
