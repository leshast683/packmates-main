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

    /// False until the first signed-in screen actually has something to
    /// show. The session check finishing is NOT the same moment: route
    /// flipped to .loggedIn as soon as Supabase answered, the splash came
    /// down, and Home then put up a second loading screen of its own
    /// while it fetched trips. Two waits, two loading screens, for one
    /// launch. RootView keeps the splash up until this is true, so there
    /// is one.
    ///
    /// Set on success OR failure — this gates a splash, so a failed load
    /// must still let the app through to show whatever it can.
    var initialContentReady = false

    /// Set by SignupView right after a successful registration - the
    /// ONLY signal that gates the Welcome Tour (RootView's LoggedInGate),
    /// matching web's signup.html, which redirects straight to
    /// welcomeTour.html after signup rather than checking profile.tourSeen
    /// on every future login. A returning user whose tourSeen happens to
    /// be false (e.g. an account created before this flag existed) must
    /// never see the tour just from logging in again.
    var justSignedUp = false

    /// Set before calling `authService.logout()` so the SIGNED_OUT
    /// auth-state event that follows is recognized as expected rather than
    /// treated as an unexpected session expiry.
    private var intentionalSignOut = false

    private var authStateTask: Task<Void, Never>?

    /// Splash screen stays up at least this long from app launch, even if
    /// the session check resolves instantly - purely a branding pacing
    /// choice (the user asked for it explicitly), not something the app
    /// actually needs to finish loading.
    private let launchTime = Date()
    private let minimumSplashDuration: TimeInterval = 3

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
        /* After the session is gone, not before: anything still running
           when signOut() lands could otherwise re-seed a cache on its way
           out. See SignedInDataStore for what this leaves behind if it
           doesn't run — in short, the next account to sign in on this
           device could be shown the previous one's packing state. */
        SignedInDataStore.clearAll()
        NotificationChecks.shared.stop()
    }

    private func handleAuthStateChange(event: AuthChangeEvent, session: Session?) async {
        switch event {
        case .initialSession:
            // Nothing else runs during the splash hold - a system
            // permission dialog (push notifications) firing mid-splash
            // would be exactly the kind of "other thing popping up" this
            // delay exists to avoid, so language/push setup only starts
            // once the real app is already on screen.
            await waitForMinimumSplashDuration()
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

    private func waitForMinimumSplashDuration() async {
        let remaining = minimumSplashDuration - Date().timeIntervalSince(launchTime)
        guard remaining > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
    }

    /// Pulls the account's synced display preferences (language + °F/°C)
    /// in one profile fetch — both are stored per-profile so they follow
    /// the user across devices, not per-device settings.
    private func loadLanguage(userId: UUID) async {
        guard let profile = try? await ProfileRepository().fetch(userId: userId) else { return }
        if let language = profile.language, !language.isEmpty {
            LanguageManager.shared.currentLanguage = language
        }
        if let tempUnit = profile.tempUnit, !tempUnit.isEmpty {
            TempUnitManager.shared.selectUnit(tempUnit)
        }
    }
}
