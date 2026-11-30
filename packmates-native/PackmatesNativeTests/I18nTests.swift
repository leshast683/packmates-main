import Testing
@testable import PackmatesNative

@Suite("I18n")
struct I18nTests {
    @Test("looks up the correct language's value")
    func looksUpCorrectLanguage() {
        #expect(I18n.tr("login.signIn", language: "en") == "Sign In")
        let es = I18n.tr("login.signIn", language: "es")
        #expect(es != "Sign In") // Spanish should have its own real translation
        #expect(!es.isEmpty)
    }

    @Test("falls back to English when the current language is missing a key")
    func fallsBackToEnglish() {
        // No real key is missing from any shipped language in this dataset,
        // so this specifically tests the fallback mechanism using a
        // genuinely nonexistent language code (simulating a key present in
        // en but a dict with nothing for it).
        let result = I18n.tr("login.signIn", language: "xx")
        #expect(result == "Sign In")
    }

    @Test("falls back to the raw key when not found in any language")
    func fallsBackToRawKey() {
        #expect(I18n.tr("this.key.does.not.exist", language: "en") == "this.key.does.not.exist")
    }

    @Test("substitutes {placeholder} variables exactly like tr(key, vars)")
    func substitutesPlaceholders() {
        let result = I18n.tr("profile.hero.greetingWithName", ["name": "Alex"], language: "en")
        #expect(result == "Hey, Alex! 👋")
    }

    @Test("HTML <strong> tags were converted to Markdown bold during generation")
    func htmlConvertedToMarkdown() {
        let result = I18n.tr("notif.default.addedToTrip", ["name": "Alex", "destination": "Tokyo"], language: "en")
        #expect(result.contains("**Alex**"))
        #expect(!result.contains("<strong>"))
    }

    @Test("every language present in the source has a non-trivial number of keys")
    func everyLanguageHasKeys() {
        for lang in ["en", "es", "uk", "pt", "de", "fr", "ja"] {
            let count = Translations.dict[lang]?.count ?? 0
            #expect(count > 500, "\(lang) has suspiciously few keys: \(count)")
        }
    }

    @Test("item name translation: English passthrough, other languages translated")
    func itemNameTranslation() {
        #expect(I18n.itemName("Passport", language: "en") == "Passport")
        let es = I18n.itemName("Passport", language: "es")
        #expect(es != "Passport")
        #expect(!es.isEmpty)
    }

    @Test("item name translation falls back to English name when missing")
    func itemNameFallback() {
        #expect(I18n.itemName("Totally Not A Real Item", language: "es") == "Totally Not A Real Item")
    }
}
