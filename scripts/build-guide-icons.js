#!/usr/bin/env node
/**
 * Inline the app's own item artwork into packing-guide.html.
 *
 *   node scripts/build-guide-icons.js            # rewrite the page
 *   node scripts/build-guide-icons.js --check    # verify it's current
 *
 * WHY A BUILD STEP
 * The guide is a static marketing page; pulling in packing-icons.js at
 * runtime would cost 80KB on a page whose whole job is to load fast. So
 * the icons are resolved here with the real getItemIcon() and baked in.
 *
 * That trades a network cost for a drift risk — an icon rule changes and
 * the guide quietly keeps the old art. test/packing-guide-icons.test.js
 * closes that by re-resolving every label and failing if the inlined
 * markup disagrees, so `npm test` catches it rather than a reader.
 *
 * Each <div class="pg-checklist"> carries data-cat, which is the ITEM_DB
 * category name getItemIcon() falls back on when no name rule matches.
 * Gender is 'female', matching the icon art the app shows to everyone
 * except an explicitly male profile (see getIconGenderMark).
 */
const fs = require('fs');
const path = require('path');
const { getItemIcon } = require('../packing-icons.js');

const PAGE = path.resolve(__dirname, '..', 'packing-guide.html');
const check = process.argv.includes('--check');

/* The guide's own section ids, mapped to the ITEM_DB category whose
   fallback icon best fits that section. */
const SECTION_CATEGORY = {
  beach: 'Beach',
  business: 'Business Trip',
  hiking: 'Hiking',
  ski: 'Snow Sports',
  city: 'City Sightseeing',
  essentials: 'Essentials',
};

const decode = s => s.replace(/&amp;/g, '&');

function build(html) {
  return html.replace(
    /<section class="pg-section" id="([a-z]+)">([\s\S]*?)<\/section>/g,
    (section, id, body) => {
      const cat = SECTION_CATEGORY[id];
      if (!cat) return section;

      const withCat = body.replace(
        /<div class="pg-checklist"[^>]*>/,
        `<div class="pg-checklist" data-cat="${cat}">`
      );

      const withIcons = withCat.replace(
        /<span class="pg-item">(?:<span class="pg-item-icon">[\s\S]*?<\/span>\s*<span class="pg-item-name">)?([\s\S]*?)(?:<\/span>)?<\/span>/g,
        (_, label) => {
          const name = label.trim();
          const icon = getItemIcon(decode(name), cat, 'female');
          return `<span class="pg-item">`
            + `<span class="pg-item-icon">${icon}</span>`
            + `<span class="pg-item-name">${name}</span>`
            + `</span>`;
        }
      );

      return `<section class="pg-section" id="${id}">${withIcons}</section>`;
    }
  );
}

const current = fs.readFileSync(PAGE, 'utf8');
const built = build(current);

if (built === current) {
  console.log('packing-guide.html icons are current.');
  process.exit(0);
}

if (check) {
  console.error('\npacking-guide.html is out of date with packing-icons.js.');
  console.error('Run: node scripts/build-guide-icons.js\n');
  process.exit(1);
}

fs.writeFileSync(PAGE, built);
const n = (built.match(/class="pg-item-icon"/g) || []).length;
console.log(`Inlined ${n} item icons into packing-guide.html.`);
