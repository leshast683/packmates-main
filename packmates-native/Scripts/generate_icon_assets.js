#!/usr/bin/env node
// Regenerates PackingIconNames.swift and the icon_* imagesets in
// Assets.xcassets from the CURRENT lib/packing-items.js + packing-icons.js
// in the website repo. Run this again whenever either file changes.
//
//   node packmates-native/Scripts/generate_icon_assets.js
//
// It queries the real getItemIcon() for every (category, name, gender)
// combination in ITEM_DB, so the native app's icons always match the web
// app's exactly — including every collision-avoidance quirk in that
// ~280-rule chain — without hand-porting that logic.
const fs = require('fs');
const path = require('path');

const SCRIPTS_DIR = __dirname;
const NATIVE_DIR = path.join(SCRIPTS_DIR, '..');
const REPO = path.join(NATIVE_DIR, '..');
const ASSETS_DIR = path.join(NATIVE_DIR, 'PackmatesNative/Resources/Assets.xcassets');
const OUT_SWIFT = path.join(NATIVE_DIR, 'PackmatesNative/Core/PackingEngine/PackingIconNames.swift');
const REMOTE_SOURCES_DIR = path.join(SCRIPTS_DIR, 'remote_icon_sources');

const itemsSrc = fs.readFileSync(path.join(REPO, 'lib/packing-items.js'), 'utf8');
const { ITEM_DB } = new Function(itemsSrc + '; return { ITEM_DB };')();
const iconsSrc = fs.readFileSync(path.join(REPO, 'packing-icons.js'), 'utf8');
const { getItemIcon, PACKING_ICONS } = new Function(iconsSrc + '; return { getItemIcon, PACKING_ICONS };')();

// A handful of item icons are hosted on Vercel Blob instead of bundled as
// local img/*.png files. Re-hosted locally here (pre-downsized from their
// original 1024x1024 source to ~180x180 — plenty for a 60pt@3x icon,
// instead of needlessly shipping six ~1.5MB files) rather than fetched
// over the network at runtime, since it's a small, fixed, already-known
// set with no reason to take on a network dependency for it.
const REMOTE_NAME_MAP = {
  'image-xylXWxjRoBYdaH9IPOx1080olvl5Ur.png': 'credit_card',
  'image-KuYCB2ggXWqJ9fLErN8ArVlWCqFtTU.png': 'charger',
  'image-UaDOopPLRhMS296mFjwtpnyb41NCad.png': 'crocs',
  'image-wzmb2LUWgt0zxCRp3ZqEvNf1qduRuR.png': 'tennis_shoes',
  'image-AmqZZr6gQE3C9i2NzN6ZywoONrlwQD.png': 'action_camera',
  'image-IggFBTZj6FLZJOSOZIjFlIU8ntmuyv.png': 'hiking_boots',
};

const genders = ['male', 'female', 'nonbinary', ''];
const lookup = {}; // "Category::Name::Gender" -> assetName (or null = inline fallback, no asset)
const assetSources = new Map(); // assetName -> source file path

function assetNameFor(svg) {
  const localMatch = svg.match(/href="img\/([^"]+)\.png"/);
  if (localMatch) {
    const assetName = localMatch[1];
    if (!assetSources.has(assetName)) {
      assetSources.set(assetName, path.join(REPO, 'img', localMatch[1] + '.png'));
    }
    return assetName;
  }
  const remoteMatch = svg.match(/href="(https:[^"]+)"/);
  if (remoteMatch) {
    const filename = remoteMatch[1].split('/').pop();
    const assetName = REMOTE_NAME_MAP[filename];
    if (!assetName) throw new Error('Unmapped remote icon — add it to REMOTE_NAME_MAP: ' + filename);
    if (!assetSources.has(assetName)) {
      assetSources.set(assetName, path.join(REMOTE_SOURCES_DIR, filename));
    }
    return assetName;
  }
  return null; // inline hand-drawn fallback (e.g. Robe, never actually suggested)
}

for (const [cat, items] of Object.entries(ITEM_DB)) {
  for (const item of items) {
    for (const g of genders) {
      const svg = getItemIcon(item.name.toLowerCase(), cat, g);
      lookup[`${cat}::${item.name}::${g}`] = assetNameFor(svg);
    }
  }
}

/* ── Icon keys usable by AI-added items ──────────────────────────────────
   An AI-added item has no ITEM_DB entry, so /api/packing-hints makes the
   model choose an icon by PACKING_ICONS key and rejects anything else. Web
   can render any of those 259 keys straight from the object, but native can
   only render the ones that actually resolve to a bundled imageset — so the
   two clients would silently disagree for any key that doesn't.

   The intersection is computed here, where the SVG -> asset mapping already
   lives, and written out for both consumers: byIconKey for native, and
   lib/icon-asset-keys.json for the server-side validator. That way the model
   is only ever offered icons BOTH clients can draw.

   It resolves names by hand rather than calling assetNameFor, because that
   function REGISTERS whatever it resolves into assetSources and everything
   there gets copied into Assets.xcassets — running it over all 259 icons
   would bundle artwork for icons no item uses. So an icon qualifies only
   if the ITEM_DB pass above already bundled it, with one deliberate
   exception below. */

/* Icons with no ITEM_DB entry that are bundled anyway, because the AI
   "Just in case" section can surface these items even though the
   deterministic engine never suggests them. Without this they'd be dropped
   as unreferenced and the model would have no icon to choose for exactly
   the items that section exists to cover. Keep it short — every entry is
   real bytes in the app. */
const AI_ONLY_ICON_KEYS = [
  // Style pieces — never required, but reasonable to offer.
  'leather_jacket', 'denim_jacket', 'bomber_jacket', 'chinos', 'espadrilles',
  'vest',
  // Optional gear. These were `suggest: true` in Electronics, so a tripod
  // and a drone rode along on every single trip anyone ever planned.
  'smart_watch', 'tripod', 'drone', 'usb_drive',
  // Not an ITEM_DB name — it appears on shared/demo trips and on the AI
  // shelf, so nothing would bundle its artwork otherwise.
  'pain_relievers', 'boarding_pass', 'laundry_bag', 'travel_games', 'ziplock_bags', 'headlamp', 'sunburn_relief', 'compass', 'evening_outfit', 'gaiters', 'reusable_utensils', 'trail_runners', 'beach_mat', 'sewing_kit', 'day_bag', 'binoculars', 'hand_cream', 'antibacterial_wipes', 'cardigan', 'altitude_tablets', 'travel_insurance', 'travel_mug', 'packing_cubes', 'lodge_confirmation', 'linen_trousers', 'dry_bag', 'travel_tissues', 'breath_spray', 'cold_medicine', 'throat_lozenges',
  // Warmer variants of something the list already carries. These were
  // dropped from ITEM_DB because suggesting both Wool Socks AND Thermal
  // Socks (or Sweater AND Fleece Sweater) is the same item twice — but
  // they're still a sensible "take them if you're worried about the cold",
  // which is exactly what the Just in case shelf is for.
  'thermal_socks', 'fleece_sweater', 'fleece_vest', 'hand_warmers',
];

const byIconKey = {};
for (const [iconKey, svg] of Object.entries(PACKING_ICONS)) {
  if (typeof svg !== 'string') continue;
  const local = svg.match(/href="img\/([^"]+)\.png"/);
  const remote = svg.match(/href="(https:[^"]+)"/);
  const assetName = local ? local[1]
    : (remote ? REMOTE_NAME_MAP[remote[1].split('/').pop()] : null);
  if (!assetName) continue;
  // An AI-only icon isn't referenced by any item, so register its source
  // here or nothing would copy it into the asset catalog.
  if (!assetSources.has(assetName) && AI_ONLY_ICON_KEYS.includes(iconKey) && local) {
    assetSources.set(assetName, path.join(REPO, 'img', local[1] + '.png'));
  }
  if (assetSources.has(assetName)) byIconKey[iconKey] = assetName;
}

// ── Write asset catalog imagesets ──────────────────────────────────────
for (const entry of fs.readdirSync(ASSETS_DIR)) {
  if (entry.startsWith('icon_')) fs.rmSync(path.join(ASSETS_DIR, entry), { recursive: true, force: true });
}
let copiedCount = 0;
for (const [assetName, sourcePath] of assetSources) {
  const imagesetDir = path.join(ASSETS_DIR, `icon_${assetName}.imageset`);
  fs.mkdirSync(imagesetDir, { recursive: true });
  const destFile = `${assetName}.png`;
  fs.copyFileSync(sourcePath, path.join(imagesetDir, destFile));
  const contents = {
    images: [
      { filename: destFile, idiom: 'universal', scale: '1x' },
      { idiom: 'universal', scale: '2x' },
      { idiom: 'universal', scale: '3x' },
    ],
    info: { author: 'xcode', version: 1 },
  };
  fs.writeFileSync(path.join(imagesetDir, 'Contents.json'), JSON.stringify(contents, null, 2));
  copiedCount++;
}

// ── Write Swift lookup table ────────────────────────────────────────────
const entries = Object.entries(lookup)
  .filter(([, v]) => v !== null)
  .map(([k, v]) => `        "${k.replace(/"/g, '\\"')}": "icon_${v}",`)
  .sort();

const swift = `// GENERATED FILE — do not hand-edit.
// Regenerate with packmates-native/Scripts/generate_icon_assets.js whenever
// lib/packing-items.js or packing-icons.js change. This is a direct,
// verbatim snapshot of what the real getItemIcon() resolves for every
// (category, item name, gender) combination in ITEM_DB — guaranteeing
// pixel-for-pixel parity with the web app's icon choices, including every
// collision-avoidance quirk in its ~280 ordered substring rules, without
// hand-porting that rule chain.
import Foundation

enum PackingIconNames {
    /// Keyed by "Category::Name::Gender" (gender is "male"/"female"/
    /// "nonbinary"/"" for unset) — value is the Assets.xcassets imageset
    /// name. A key with no entry here means getItemIcon() resolved to the
    /// generic inline fallback (only "Clothing::Robe::*" today, which is
    /// never actually suggested — see ItemDatabaseReachabilityTests).
    static let lookup: [String: String] = [
${entries.join('\n')}
    ]

    /// Keyed by packing-icons.js's own PACKING_ICONS key — the vocabulary
    /// /api/packing-hints makes the model pick from for an AI-added item,
    /// which has no ITEM_DB entry and so can't be resolved via \`lookup\`.
    /// Only keys with a real bundled imageset appear here; the server
    /// validates against the same set (lib/icon-asset-keys.json) so it can
    /// never hand either client an icon the other one can't draw.
    static let byIconKey: [String: String] = [
${Object.entries(byIconKey).sort().map(([k, v]) => `        "${k}": "icon_${v}",`).join('\n')}
    ]
}
`;

fs.mkdirSync(path.dirname(OUT_SWIFT), { recursive: true });
fs.writeFileSync(OUT_SWIFT, swift);

// Shared with api/_packing-hints-validate.js — see byIconKey above.
const OUT_KEYS = path.join(REPO, 'lib/icon-asset-keys.json');
fs.writeFileSync(OUT_KEYS, JSON.stringify(Object.keys(byIconKey).sort(), null, 2) + '\n');

console.log('Icon keys offered to AI items:', Object.keys(byIconKey).length,
            'of', Object.keys(PACKING_ICONS).length, 'PACKING_ICONS keys');
console.log('Unique assets copied:', copiedCount);
console.log('Lookup entries written:', entries.length);
console.log('Entries with no asset (fallback):', Object.values(lookup).filter(v => v === null).length);
