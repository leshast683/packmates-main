import Foundation
import Observation

/// App-wide current language, independent of the device's system locale —
/// matching the web app's `profile.language` setting. A single shared
/// instance (same pragmatic style as the global `supabase` client) rather
/// than environment-injected, since it's pure app-wide UI state with no
/// per-screen configuration needed.
@MainActor
@Observable
final class LanguageManager {
    static let shared = LanguageManager()

    private static let supportedCodes: Set<String> = ["en", "es", "uk", "pt", "de", "fr", "ja"]
    private static let storageKey = "pm_language"

    /// Cached in UserDefaults on every change so SplashView can show the
    /// right language's icon immediately on next launch, before the
    /// profile (which holds the real source of truth) has loaded from the
    /// network - falls back to the device's own locale for a genuinely
    /// first launch, matching web's own `(navigator.language || 'en')`
    /// fallback pattern.
    var currentLanguage: String {
        didSet {
            guard oldValue != currentLanguage else { return }
            UserDefaults.standard.set(currentLanguage, forKey: Self.storageKey)
        }
    }

    /// Set ONLY by an explicit user pick (selectLanguage below), never by
    /// the background profile fetch on login - watched by RootView to
    /// trigger the full-screen language-badge splash, matching web's
    /// showLangSwitchSplash(). Using a dedicated signal instead of
    /// observing currentLanguage directly means a profile load that
    /// silently updates the language (e.g. right after signing in on a
    /// new device) never pops this confirmation animation.
    var switchAnimationLanguage: String?

    private init() {
        if let saved = UserDefaults.standard.string(forKey: Self.storageKey), Self.supportedCodes.contains(saved) {
            currentLanguage = saved
        } else {
            let deviceCode = String(Locale.current.language.languageCode?.identifier.prefix(2) ?? "en")
            currentLanguage = Self.supportedCodes.contains(deviceCode) ? deviceCode : "en"
        }
    }

    /// Port of web's setLang() - the user explicitly picked a language in
    /// the Settings dropdown (as opposed to it being loaded from a
    /// fetched profile).
    func selectLanguage(_ code: String) {
        currentLanguage = code
        switchAnimationLanguage = code
    }

    func tr(_ key: String, _ vars: [String: String] = [:]) -> String {
        I18n.tr(key, vars, language: currentLanguage)
    }

    func itemName(_ englishName: String) -> String {
        I18n.itemName(englishName, language: currentLanguage)
    }
}
