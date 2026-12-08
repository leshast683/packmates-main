import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { getItemIcon } = require('../packing-icons.js');

const ROOT = path.resolve(import.meta.dirname, '..');
const html = fs.readFileSync(path.join(ROOT, 'packing-guide.html'), 'utf8');

/* packing-guide.html has the app's item artwork baked into it by
   scripts/build-guide-icons.js so the page stays a single static file
   with no 80KB runtime dependency. The cost of baking is drift: a
   changed icon rule would leave the guide silently showing the old art,
   with nothing failing. These tests are what fails instead. */

const checklists = [...html.matchAll(
  /<div class="pg-checklist" data-cat="([^"]+)">([\s\S]*?)<\/div>/g
)].map(([, cat, body]) => ({ cat, body }));

const items = checklists.flatMap(({ cat, body }) =>
  [...body.matchAll(
    /<span class="pg-item"><span class="pg-item-icon">([\s\S]*?)<\/span><span class="pg-item-name">([\s\S]*?)<\/span><\/span>/g
  )].map(([, icon, name]) => ({ cat, icon, name }))
);

describe('packing-guide.html item icons', () => {
  it('finds every checklist section', () => {
    expect(checklists.map(c => c.cat)).toEqual([
      'Beach', 'Business Trip', 'Hiking', 'Snow Sports', 'City Sightseeing', 'Essentials',
    ]);
  });

  it('gives every listed item an icon', () => {
    // Guards the regex above as much as the page: a markup change that
    // stopped matching would otherwise make every other test here pass
    // vacuously on an empty list.
    const listed = (html.match(/class="pg-item"/g) || []).length;
    expect(items).toHaveLength(listed);
    expect(listed).toBeGreaterThan(50);
  });

  it('inlines exactly what getItemIcon() resolves today', () => {
    const stale = items.filter(({ cat, icon, name }) =>
      icon !== getItemIcon(name.replace(/&amp;/g, '&'), cat, 'female')
    );
    expect(
      stale.map(s => `${s.cat} :: ${s.name}`),
      'Run: node scripts/build-guide-icons.js'
    ).toEqual([]);
  });

  it('matches every label on a name rule, never a category fallback', () => {
    // A fallback means no name rule matched — on a page whose whole point
    // is naming the item, a generic passport next to "Prescription
    // medications" is a visible wrong answer, not a graceful default.
    //
    // Resolving against a category that has no fallback entry is what
    // isolates that: the name rules still run, but an unmatched name now
    // lands on PACKING_ICONS.generic instead of a plausible-looking
    // category icon. Comparing against the real category's fallback
    // wouldn't work — Beach's fallback *is* sunscreen, so a correctly
    // matched "Sunscreen" would read as a miss.
    const generic = getItemIcon('zzz no such item zzz', '__none__', 'female');
    const fellBack = items.filter(({ name }) =>
      getItemIcon(name.replace(/&amp;/g, '&'), '__none__', 'female') === generic
    );
    expect(fellBack.map(f => f.name)).toEqual([]);
  });

  it('points every local icon at art that exists on disk', () => {
    const missing = [];
    for (const { icon, name } of items) {
      for (const [, href] of icon.matchAll(/href="([^"]+)"/g)) {
        if (href.startsWith('http')) continue;
        if (!fs.existsSync(path.join(ROOT, href))) missing.push(`${name} -> ${href}`);
      }
    }
    expect(missing).toEqual([]);
  });
});
