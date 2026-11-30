import Foundation

/// Literal port of lib/i18n.js's `tr(key, vars)`: looks up the current
/// language's dictionary, falls back to English, falls back to the raw
/// key, then substitutes `{placeholder}` tokens — exact same algorithm,
/// not Apple's String(localized:)/.xcstrings runtime (see
/// generate_translations.js's doc comment for why).
enum I18n {
    static func tr(_ key: String, _ vars: [String: String] = [:], language: String) -> String {
        let dict = Translations.dict[language] ?? Translations.dict["en"] ?? [:]
        var str = dict[key] ?? Translations.dict["en"]?[key] ?? key
        for (varKey, value) in vars {
            str = str.replacingOccurrences(of: "{\(varKey)}", with: value)
        }
        return str
    }

    /// Item names (PackingListView, etc.) — separate translation surface,
    /// no English entry needed since ItemDatabase names ARE the canonical
    /// English text already.
    static func itemName(_ englishName: String, language: String) -> String {
        guard language != "en" else { return englishName }
        return ItemTranslations.dict[language]?[englishName] ?? englishName
    }
}
