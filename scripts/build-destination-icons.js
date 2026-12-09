#!/usr/bin/env node
/**
 * Keep the item icons on the destination guides in step with
 * packing-icons.js.
 *
 *   node scripts/build-destination-icons.js            # rewrite
 *   node scripts/build-destination-icons.js --check    # verify
 *
 * WHY
 * The guides have their artwork baked into the HTML, the same trade as
 * packing-guide.html: no 80KB runtime dependency on a static page, at the
 * cost of drift. They had already drifted — seven Day Bags drawing the
 * beach-bag tote, four Cover-Ups and an Evening Outfit on the generic
 * glyph after those rules were added.
 *
 * WHAT IT WILL NOT DO
 * These pages' section headings are editorial ("Lisbon's Hills", "The
 * Downpour Hour"), not ITEM_DB categories, so there is no category to
 * resolve a fallback against. Every item is therefore resolved against a
 * category that has no fallback entry: a name that matches one of
 * getItemIcon's rules gets that rule's artwork, and a name that matches
 * nothing resolves to the generic glyph and is LEFT EXACTLY AS IT IS.
 *
 * That last part matters. Roughly 30 items on these pages are editorial
 * names with no rule ("Fitted Layers", "Motorbike Mask"), and some were
 * given artwork by hand. Overwriting those with a generic glyph would be
 * a visible regression, so this only ever replaces an icon when it has a
 * definite, rule-derived answer.
 */
const fs = require('fs');
const path = require('path');
const { getItemIcon } = require('../packing-icons.js');

const REPO = path.resolve(__dirname, '..');
const check = process.argv.includes('--check');

/* A category with no CAT_FALLBACK_ICONS entry, so an unmatched name lands
   on PACKING_ICONS.generic instead of a plausible-looking category icon —
   which is what lets "matched a rule" be told from "matched nothing". */
const NO_CATEGORY = '__none__';
const GENERIC = getItemIcon('zzz no such item zzz', NO_CATEGORY, 'female');

const ITEM_RE = /(<span class="pg-item pg-item--icon"><span class="pg-item-icon">)([\s\S]*?)(<\/span>)([^<]*)(<\/span>)/g;
const PLAIN_RE = /<span class="pg-item">([^<]*)<\/span>/g;

/* What getItemIcon returns for a name whose only match is the catch-all
   `bag` rule. Fine as a fallback for a real ITEM_DB bag, but it's how
   "Small Trash Bags" ends up drawing a straw beach tote — so a plain item
   is never promoted to an icon on the strength of that rule alone. It only
   gates promotion; an item that already HAS an icon is still rewritten to
   whatever the rules say, since that icon was put there deliberately. */
const CATCHALL_BAG = getItemIcon('qqqq bag', NO_CATEGORY, 'female');

const pages = fs.readdirSync(REPO).filter(f => /-packing-list\.html$/.test(f)).sort();
let changedFiles = [];
let changedItems = 0;
let promoted = 0;
let leftAlone = 0;

for (const page of pages) {
  const file = path.join(REPO, page);
  const src = fs.readFileSync(file, 'utf8');

  let out = src.replace(ITEM_RE, (whole, open, icon, closeIcon, name, closeItem) => {
    const want = getItemIcon(name.replace(/&amp;/g, '&'), NO_CATEGORY, 'female');
    if (want === GENERIC) { leftAlone++; return whole; }
    if (want === icon) return whole;
    changedItems++;
    return open + want + closeIcon + name + closeItem;
  });

  /* Fill in the stragglers: a few pages still had plain checkbox rows
     sitting next to icon rows. Only on pages that already use icons —
     carry-on-packing-list.html has none at all and its entries are prose
     ("Packing cubes (they're the real space-saver, not vacuum bags)"), so
     giving it icons would be a redesign, not an icon update. */
  if (src.includes('pg-item pg-item--icon')) {
    out = out.replace(PLAIN_RE, (whole, name) => {
      const want = getItemIcon(name.replace(/&amp;/g, '&'), NO_CATEGORY, 'female');
      if (want === GENERIC || want === CATCHALL_BAG) { leftAlone++; return whole; }
      promoted++;
      return `<span class="pg-item pg-item--icon"><span class="pg-item-icon">${want}</span>${name}</span>`;
    });
  }

  if (out === src) continue;
  changedFiles.push(page);
  if (!check) fs.writeFileSync(file, out);
}

if (check && changedFiles.length) {
  console.error('\nThese destination guides are out of date with packing-icons.js:');
  changedFiles.forEach(f => console.error('  ' + f));
  console.error('\nRun: node scripts/build-destination-icons.js\n');
  process.exit(1);
}

console.log(
  check
    ? `Destination guide icons are current (${leftAlone} editorial names left as-is).`
    : `Replaced ${changedItems} stale icon(s), gave ${promoted} plain item(s) one, ` +
      `across ${changedFiles.length} page(s); left ${leftAlone} editorial name(s) alone.`
);
