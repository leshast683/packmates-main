#!/usr/bin/env node
/**
 * Generate the translated copies of a marketing page from the English one.
 *
 *   node scripts/build-locale-pages.js            # rewrite every locale page
 *   node scripts/build-locale-pages.js --check    # verify they're current
 *
 * WHY
 * The translated pages were hand-maintained copies of the English file. Every
 * edit to the English page — a new section, a reworded FAQ, a Media entry —
 * had to be repeated six times by hand, and nothing failed when it wasn't.
 * The Media section reaching es/pt/uk days after it shipped in English is
 * exactly that.
 *
 * So the English page is the only source. Each locale contributes a JSON map
 * of English source line -> translated line (in lib/locales/<page>.<loc>.json),
 * and everything structural — <html lang>, canonical/og:url, the hreflang
 * block, the language switcher — is derived here rather than translated.
 *
 * The maps were extracted from the existing hand-written pages, and `--check`
 * regenerates all of them: es/pt/uk must come back byte-identical to what
 * was already shipped, which is what proves the generator reproduces the
 * hand-written work rather than quietly rewriting it.
 */
const fs = require('fs');
const path = require('path');

const REPO = path.resolve(__dirname, '..');
const LOCALE_DIR = path.join(REPO, 'lib', 'locales');
const check = process.argv.includes('--check');
/* --page=<base> narrows to one page. Only for working on a single page's
   maps; the unfiltered run is what CI and the commit hook care about. */
const only = (process.argv.find(a => a.startsWith('--page=')) || '').slice(7);
/* --locales=a,b narrows to some locales. Same caveat as --page. */
const onlyLocales = ((process.argv.find(a => a.startsWith('--locales=')) || '').slice(10) || '').split(',').filter(Boolean);

/* `hreflang` is the tag search engines index on; `label` is the switcher
   chip; `nav` is its aria-label, which is read aloud and so belongs in the
   page's own language. pt is pt-BR throughout because the copy is
   Brazilian, not European. */
const LOCALES = {
  es: { lang: 'es',    hreflang: 'es',    label: 'ES', nav: 'Idioma' },
  uk: { lang: 'uk',    hreflang: 'uk',    label: 'UK', nav: 'Мова' },
  pt: { lang: 'pt-BR', hreflang: 'pt-BR', label: 'PT', nav: 'Idioma' },
  de: { lang: 'de',    hreflang: 'de',    label: 'DE', nav: 'Sprache' },
  fr: { lang: 'fr',    hreflang: 'fr',    label: 'FR', nav: 'Langue' },
  ja: { lang: 'ja',    hreflang: 'ja',    label: 'JA', nav: '言語' },
};

/* Links whose target has no translated page. packing-assistant's locale
   footers drop them; packing-list-generator's keep them with a translated
   label and an English destination. Neither is obviously right, and the
   two pages shipped that way, so it stays a per-page choice
   (`dropEnOnlyLinks`) rather than a rule invented here. */
const EN_ONLY_LINKS = [
  'packing-list-app.html',
  'shared-packing-list-app.html',
];

/* Stamped the same way scripts/stamp-assets.js does, so a line this script
   emits is already current and `stamp-assets.js --check` stays quiet. A
   plain path would be stamped by that script and then stripped again by the
   next run of this one. */
function stamped(rel) {
  const crypto = require('crypto');
  const h = crypto.createHash('md5').update(fs.readFileSync(path.join(REPO, rel))).digest('hex').slice(0, 8);
  return `${rel}?v=${h}`;
}

/* Pages that have translated copies. `order` is the switcher order, which
   is also the hreflang order — English first, then by when each was added,
   so an existing page's block only ever grows at the end.

   `inject` is for the handful of lines a locale page needs that the English
   one genuinely doesn't — the generator page translates item and category
   names at runtime, which costs it an i18n.js include and two helpers. They
   live here rather than in the translation maps because they're the same
   code in every locale; only LANG changes. */
const PAGES = [
  { base: 'packing-assistant', order: ['es', 'uk', 'pt', 'de', 'fr', 'ja'], dropEnOnlyLinks: true },
  {
    base: 'packing-list-generator',
    order: ['es', 'uk', 'pt', 'de', 'fr', 'ja'],
    inject: [
      {
        anchor: /^  <script src="packing-icons\.js/, position: 'before',
        lines: () => [`  <script src="${stamped('lib/i18n.js')}"></script>`],
      },
      {
        /* Anchored on selectedGender, not on `(function () {` — the page
           has two of those, and the first is the cookie banner. */
        anchor: /^      let selectedGender = '';$/, position: 'before',
        lines: (loc) => [`      const LANG = '${loc}';`],
      },
      {
        anchor: /^      let selectedGender = '';$/, position: 'after',
        lines: () => [
          ``,
          `      function localItem(name) {`,
          `        const dict = (typeof ITEM_TRANSLATIONS !== 'undefined' && ITEM_TRANSLATIONS[LANG]) || {};`,
          `        return dict[name] || name;`,
          `      }`,
          `      function localCategory(cat) {`,
          `        const key = (typeof CATEGORY_KEYS !== 'undefined' && CATEGORY_KEYS[cat]) || null;`,
          `        if (!key) return cat;`,
          `        const dict = (typeof TRANSLATIONS !== 'undefined' && TRANSLATIONS[LANG]) || {};`,
          `        const enDict = (typeof TRANSLATIONS !== 'undefined' && TRANSLATIONS.en) || {};`,
          `        return dict[key] || enDict[key] || cat;`,
          `      }`,
        ],
      },
    ],
  },
];

const file = (base, loc) => path.join(REPO, loc ? `${base}-${loc}.html` : `${base}.html`);
const url = (base, loc) => `https://packmatesai.com/${loc ? `${base}-${loc}` : base}.html`;

function hreflangBlock(base, order, indent = '  ') {
  const rows = [`<link rel="alternate" hreflang="en" href="${url(base)}">`];
  for (const loc of order) {
    rows.push(`<link rel="alternate" hreflang="${LOCALES[loc].hreflang}" href="${url(base, loc)}">`);
  }
  rows.push(`<link rel="alternate" hreflang="x-default" href="${url(base)}">`);
  return rows.map(r => indent + r).join('\n');
}

function switcherBlock(base, order, current, indent = '        ') {
  const nav = current ? LOCALES[current].nav : 'Language';
  const rows = [`<nav class="pg-lang-switch" aria-label="${nav}">`];
  const chip = (loc) => {
    const label = loc ? LOCALES[loc].label : 'EN';
    return loc === current
      ? `  <span class="current">${label}</span>`
      : `  <a href="${loc ? `${base}-${loc}.html` : `${base}.html`}">${label}</a>`;
  };
  rows.push(chip(null));
  for (const loc of order) rows.push(chip(loc));
  rows.push(`</nav>`);
  return rows.map(r => indent + r).join('\n');
}

/* Replace the existing hreflang run and switcher nav wherever they sit,
   rather than assuming line numbers — the English page gets edited. */
function replaceBlock(html, startRe, endRe, replacement) {
  const lines = html.split('\n');
  const start = lines.findIndex(l => startRe.test(l));
  if (start === -1) return null;
  let end = start;
  while (end < lines.length && !endRe.test(lines[end])) end++;
  if (end >= lines.length) return null;
  return [...lines.slice(0, start), replacement, ...lines.slice(end + 1)].join('\n');
}

function buildLocale(base, order, loc, inject = [], dropEnOnlyLinks = false) {
  let src = fs.readFileSync(file(base), 'utf8');
  const mapPath = path.join(LOCALE_DIR, `${base}.${loc}.json`);
  const map = JSON.parse(fs.readFileSync(mapPath, 'utf8'));

  /* Injections go in before translation so an injected line can't
     accidentally be translated, and are anchored by content rather than
     line number because the English page keeps being edited. */
  for (const rule of inject) {
    const lines = src.split('\n');
    const at = lines.findIndex(l => rule.anchor.test(l));
    if (at === -1) throw new Error(`${base}: no line matched ${rule.anchor}`);
    const insertAt = rule.position === 'before' ? at : at + 1;
    lines.splice(insertAt, 0, ...rule.lines(loc));
    src = lines.join('\n');
  }

  const unused = new Set(Object.keys(map));
  let out = src.split('\n').filter(line => {
    const href = line.match(/^\s*<a href="([^"]+)">/);
    return !(dropEnOnlyLinks && href && EN_ONLY_LINKS.includes(href[1]));
  }).map(line => {
    if (Object.prototype.hasOwnProperty.call(map, line)) {
      unused.delete(line);
      return map[line];
    }
    return line;
  }).join('\n');

  // Structural: language, self-referencing URLs, then the two blocks.
  out = out.replace('<html lang="en">', `<html lang="${LOCALES[loc].lang}">`);
  out = out.split(url(base)).join(url(base, loc));

  const withHreflang = replaceBlock(
    out,
    /<link rel="alternate" hreflang="en"/,
    /hreflang="x-default"/,
    hreflangBlock(base, order)
  );
  if (!withHreflang) throw new Error(`${base}: could not find the hreflang block`);
  out = withHreflang;

  const withSwitcher = replaceBlock(
    out,
    /<nav class="pg-lang-switch"/,
    /<\/nav>/,
    switcherBlock(base, order, loc)
  );
  if (!withSwitcher) throw new Error(`${base}: could not find the language switcher`);
  out = withSwitcher;

  return { out, unused: [...unused] };
}

/* The English page owns the hreflang block and switcher too — adding a
   locale has to reach it, or the new pages are unreachable and unindexed. */
function buildEnglish(base, order) {
  let out = fs.readFileSync(file(base), 'utf8');
  out = replaceBlock(out, /<link rel="alternate" hreflang="en"/, /hreflang="x-default"/,
                     hreflangBlock(base, order));
  if (!out) throw new Error(`${base}: could not find the hreflang block`);
  out = replaceBlock(out, /<nav class="pg-lang-switch"/, /<\/nav>/,
                     switcherBlock(base, order, null));
  if (!out) throw new Error(`${base}: could not find the language switcher`);
  return out;
}

let stale = [];
let written = 0;

for (const { base, order, inject, dropEnOnlyLinks } of PAGES) {
  if (only && base !== only) continue;
  const targets = [[null, buildEnglish(base, order)]];
  for (const loc of (onlyLocales.length ? order.filter(l => onlyLocales.includes(l)) : order)) {
    const { out, unused } = buildLocale(base, order, loc, inject, dropEnOnlyLinks);
    if (unused.length) {
      console.warn(`\n${base}.${loc}.json has ${unused.length} entries that matched nothing:`);
      unused.slice(0, 5).forEach(u => console.warn('   ' + u.slice(0, 100)));
      console.warn('  (the English line probably changed — update the map)');
    }
    targets.push([loc, out]);
  }

  for (const [loc, out] of targets) {
    const dest = file(base, loc);
    const current = fs.existsSync(dest) ? fs.readFileSync(dest, 'utf8') : null;
    if (current === out) continue;
    if (check) { stale.push(path.basename(dest)); continue; }
    fs.writeFileSync(dest, out);
    written++;
    console.log(`wrote ${path.basename(dest)}`);
  }
}

if (check && stale.length) {
  console.error('\nThese locale pages are out of date with the English source:');
  stale.forEach(s => console.error('  ' + s));
  console.error('\nRun: node scripts/build-locale-pages.js\n');
  process.exit(1);
}

console.log(check ? 'Locale pages are current.' : `Done — ${written} file(s) changed.`);
