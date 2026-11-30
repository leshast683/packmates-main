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

    var currentLanguage: String = "en"

    private init() {}

    func tr(_ key: String, _ vars: [String: String] = [:]) -> String {
        I18n.tr(key, vars, language: currentLanguage)
    }

    func itemName(_ englishName: String) -> String {
        I18n.itemName(englishName, language: currentLanguage)
    }
}
