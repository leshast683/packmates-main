#!/usr/bin/env node
// Regenerates Translations.swift and ItemTranslations.swift from the
// CURRENT lib/i18n.js in the website repo. Run again whenever that file
// changes:
//
//   node packmates-native/Scripts/generate_translations.js
//
// Loads TRANSLATIONS/ITEM_TRANSLATIONS directly out of the real JS (same
// sandboxed new Function() technique used by generate_icon_assets.js), so
// the generated Swift data is a verbatim snapshot, not a hand-transcription.
//
// Design choice (deliberate, documented): this generates plain Swift
// dictionaries, NOT a Localizable.xcstrings consumed via Apple's
// String(localized:)/NSLocalizedString runtime. Reason: the web app's
// language is a per-PROFILE setting independent of the device's system
// locale (tr(key, vars) looks up whatever language the user picked in
// Settings, not the OS language) — mixing that with Apple's system-locale-
// driven .xcstrings runtime lookup would require fighting the framework's
// own model rather than working with it. A plain Swift dictionary + a
// hand-written tr(key:vars:language:) (see I18n.swift) replicates the JS
// tr()'s exact lookup/fallback/substitution algorithm with no ambiguity,
// and is just as easy to keep in sync by re-running this script.
const fs = require('fs');
const path = require('path');

const SCRIPTS_DIR = __dirname;
const NATIVE_DIR = path.join(SCRIPTS_DIR, '..');
const REPO = path.join(NATIVE_DIR, '..');
const OUT_DIR = path.join(NATIVE_DIR, 'PackmatesNative/Core/I18n');

const i18nSrc = fs.readFileSync(path.join(REPO, 'lib/i18n.js'), 'utf8');
const { TRANSLATIONS, ITEM_TRANSLATIONS } = new Function(i18nSrc + '; return { TRANSLATIONS, ITEM_TRANSLATIONS };')();

const LANGUAGES = ['en', 'es', 'uk', 'pt', 'de', 'fr', 'ja'];

/* Strings the app has and the website doesn't.
 *
 * This generator rewrites Translations.swift wholesale from lib/i18n.js,
 * so anything the app needs that the site has no use for was silently
 * deleted the next time anyone ran it — which is exactly what happened:
 * the camera-permission strings, the join-trip sheet and the welcome
 * hero all vanished in one run, and nothing failed, because a missing
 * key falls back to the key itself at runtime.
 *
 * Keeping them here means the file stays genuinely generated AND the
 * app's own strings survive. Add native-only strings here, not to the
 * .swift file. The guard below refuses to write if the existing file
 * holds a key that is in neither source, which is the same mistake
 * caught earlier instead of later. */
const NATIVE_ONLY = require('./native-only-strings.json');

function swiftStringLiteral(s) {
  return JSON.stringify(s); // JSON string escaping is a valid Swift string literal superset for our content (no control chars expected)
}

// ── Translations.swift ──────────────────────────────────────────────────
// Keyed by language first, matching TRANSLATIONS' own shape exactly, so a
// missing key in a non-English language is genuinely absent here too (not
// pre-resolved) — I18n.tr() does the same dict[key] ?? en[key] ?? key
// fallback chain at runtime that the JS does.
{
  let out = `// GENERATED FILE — do not hand-edit.
// Regenerate with packmates-native/Scripts/generate_translations.js
// whenever lib/i18n.js changes. Verbatim snapshot of TRANSLATIONS, keyed
// [language][key] exactly like the source — HTML <strong> tags converted
// to Markdown ** bold ** (SwiftUI's Text renders Markdown natively; there
// is no HTML renderer to match the web app's innerHTML usage).
enum Translations {
    static let dict: [String: [String: String]] = [\n`;

  /* Refuse to silently drop anything. Every key already in the file must
     come from one of the two sources; if it doesn't, it was hand-added
     and this run would delete it. */
  const existingPath = path.join(OUT_DIR, 'Translations.swift');
  if (fs.existsSync(existingPath)) {
    const existing = fs.readFileSync(existingPath, 'utf8');
    const existingKeys = new Set([...existing.matchAll(/^\s*"([^"]+)":\s*"/gm)].map((m) => m[1]));
    const known = new Set([
      ...LANGUAGES.flatMap((l) => Object.keys(TRANSLATIONS[l] || {})),
      ...LANGUAGES.flatMap((l) => Object.keys(NATIVE_ONLY[l] || {})),
      ...LANGUAGES,
    ]);
    const orphans = [...existingKeys].filter((k) => !known.has(k));
    if (orphans.length) {
      console.error('Refusing to write: these keys exist in Translations.swift but in neither');
      console.error('lib/i18n.js nor native-only-strings.json, so this run would delete them:');
      orphans.forEach((k) => console.error('   ' + k));
      console.error('\nAdd them to packmates-native/Scripts/native-only-strings.json and re-run.');
      process.exit(1);
    }
  }

  let totalKeys = 0;
  for (const lang of LANGUAGES) {
    const entries = { ...(TRANSLATIONS[lang] || {}), ...(NATIVE_ONLY[lang] || {}) };
    out += `        "${lang}": [\n`;
    for (const [key, value] of Object.entries(entries)) {
      const converted = value
        .replace(/<strong>/g, '**').replace(/<\/strong>/g, '**')
        .replace(/<b>/g, '**').replace(/<\/b>/g, '**')
        .replace(/<em>/g, '_').replace(/<\/em>/g, '_')
        .replace(/<br\s*\/?>/g, '\n');
      out += `            ${swiftStringLiteral(key)}: ${swiftStringLiteral(converted)},\n`;
      totalKeys++;
    }
    out += `        ],\n`;
  }
  out += `    ]\n}\n`;

  fs.mkdirSync(OUT_DIR, { recursive: true });
  fs.writeFileSync(path.join(OUT_DIR, 'Translations.swift'), out);
  console.log('Translations.swift:', totalKeys, 'total key entries across', LANGUAGES.length, 'languages');
}

// ── ItemTranslations.swift ──────────────────────────────────────────────
// No 'en' entry in the source (English item names ARE the canonical
// ITEM_DB names) — keyed [language][englishItemName].
{
  let out = `// GENERATED FILE — do not hand-edit.
// Regenerate with packmates-native/Scripts/generate_translations.js
// whenever lib/i18n.js changes. Verbatim snapshot of ITEM_TRANSLATIONS —
// no "en" entry, matching the source: English item names ARE the
// canonical ItemDatabase names already.
enum ItemTranslations {
    static let dict: [String: [String: String]] = [\n`;

  let totalKeys = 0;
  for (const lang of LANGUAGES.filter(l => l !== 'en')) {
    const entries = ITEM_TRANSLATIONS[lang] || {};
    out += `        "${lang}": [\n`;
    for (const [key, value] of Object.entries(entries)) {
      out += `            ${swiftStringLiteral(key)}: ${swiftStringLiteral(value)},\n`;
      totalKeys++;
    }
    out += `        ],\n`;
  }
  out += `    ]\n}\n`;

  fs.writeFileSync(path.join(OUT_DIR, 'ItemTranslations.swift'), out);
  console.log('ItemTranslations.swift:', totalKeys, 'total key entries');
}
