#!/usr/bin/env node
/**
 * Add photos to the Community Travelers cover gallery — web AND native.
 *
 *   node scripts/add-traveler-covers.js ~/Desktop/new-photos
 *   node scripts/add-traveler-covers.js a.jpg b.png c.jpeg
 *   node scripts/add-traveler-covers.js --dry-run img/traveler-covers
 *
 * Adding a cover is four coordinated edits, and doing three of them leaves
 * a broken gallery rather than an obvious error:
 *
 *   1. img/traveler-covers/traveler_cover_<N>.jpg        (web file)
 *   2. TRAVELER_COVER_COUNT in lib/traveler-covers.js    (web count)
 *   3. Assets.xcassets/traveler_cover_<N>.imageset/      (native asset)
 *   4. TravelerCovers.count in TravelerCovers.swift      (native count)
 *
 * Skip 2 and the file is never referenced. Skip 1 and the web gallery 404s.
 * Skip 3 or 4 and the app silently falls back to a gradient for exactly the
 * travelers that hash onto the new numbers — on one platform only, which is
 * the kind of divergence nobody notices for months. This does all four.
 *
 * Sources are whatever the stock site gave you (2-17 MB, up to 7200px).
 * They're resized to 1000px wide JPEG, matching every existing cover; the
 * banner renders about 190pt tall, so that's already generous.
 *
 * Uses sips, which ships with macOS — nothing to install.
 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const REPO = path.resolve(__dirname, '..');
const COVERS_DIR = path.join(REPO, 'img/traveler-covers');
const LIB_JS = path.join(REPO, 'lib/traveler-covers.js');
const ASSETS_DIR = path.join(REPO, 'packmates-native/PackmatesNative/Resources/Assets.xcassets');
const SWIFT = path.join(REPO, 'packmates-native/PackmatesNative/Features/Discover/TravelerCovers.swift');
/* Where full-resolution originals are parked after conversion. Untracked
   and already in .vercelignore, so they stay available for a re-crop
   without being committed or deployed. */
const SOURCE_PARK = path.join(REPO, 'img/community ');

const TARGET_WIDTH = 1000;
const JPEG_QUALITY = 80;
const WARN_KB = 400;
const EXTS = new Set(['.jpg', '.jpeg', '.png', '.heic', '.webp', '.tif', '.tiff']);
const COVER_RE = /^traveler_cover_(\d+)\.jpg$/i;

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const inputs = args.filter(a => !a.startsWith('--'));

if (!inputs.length) {
  console.error('Usage: node scripts/add-traveler-covers.js [--dry-run] <dir | file...>');
  process.exit(1);
}

/* ── Collect sources ─────────────────────────────────────────────────── */
const sources = [];
for (const input of inputs) {
  const p = path.resolve(input);
  if (!fs.existsSync(p)) { console.error(`Not found: ${p}`); process.exit(1); }
  if (fs.statSync(p).isDirectory()) {
    for (const name of fs.readdirSync(p).sort()) {
      // Already-converted covers are outputs, not inputs — important when
      // the source dir IS the covers dir, which is where photos naturally
      // get dropped.
      if (COVER_RE.test(name)) continue;
      if (EXTS.has(path.extname(name).toLowerCase())) sources.push(path.join(p, name));
    }
  } else if (EXTS.has(path.extname(p).toLowerCase())) {
    sources.push(p);
  } else {
    console.error(`Skipping (unsupported type): ${p}`);
  }
}
if (!sources.length) { console.error('No new images found.'); process.exit(1); }

/* ── Next index, read off disk ───────────────────────────────────────────
   Off disk rather than off the declared count, so a file that exists but
   was never wired up can't be silently overwritten. */
const existing = fs.readdirSync(COVERS_DIR)
  .map(n => COVER_RE.exec(n)).filter(Boolean).map(m => parseInt(m[1], 10));
const startIndex = existing.length ? Math.max(...existing) + 1 : 1;

/* ── Current declared counts ─────────────────────────────────────────── */
const JS_COUNT_RE = /(const TRAVELER_COVER_COUNT = )(\d+)/;
const SWIFT_COUNT_RE = /(static let count = )(\d+)/;

const libSrc = fs.readFileSync(LIB_JS, 'utf8');
const swiftSrc = fs.readFileSync(SWIFT, 'utf8');
const jsMatch = JS_COUNT_RE.exec(libSrc);
const swiftMatch = SWIFT_COUNT_RE.exec(swiftSrc);
if (!jsMatch) { console.error(`Could not find TRAVELER_COVER_COUNT in ${LIB_JS}`); process.exit(1); }
if (!swiftMatch) { console.error(`Could not find "static let count" in ${SWIFT}`); process.exit(1); }

const jsCount = parseInt(jsMatch[2], 10);
const swiftCount = parseInt(swiftMatch[2], 10);
const onDisk = startIndex - 1;
if (jsCount !== onDisk || swiftCount !== onDisk) {
  console.error(`Counts are already out of sync — fix before adding more:`);
  console.error(`  files on disk              ${onDisk}`);
  console.error(`  lib/traveler-covers.js     ${jsCount}`);
  console.error(`  TravelerCovers.swift       ${swiftCount}`);
  process.exit(1);
}

console.log(`${sources.length} image(s) -> traveler_cover_${startIndex}..${startIndex + sources.length - 1}`);
if (dryRun) {
  sources.forEach((s, i) => console.log(`  [dry] ${path.basename(s)} -> traveler_cover_${startIndex + i}.jpg (+ imageset)`));
  console.log(`  [dry] count ${onDisk} -> ${onDisk + sources.length} in lib/traveler-covers.js and TravelerCovers.swift`);
  process.exit(0);
}

/* ── Convert ─────────────────────────────────────────────────────────── */
function dimsOf(file) {
  try {
    const out = execFileSync('sips', ['-g', 'pixelWidth', '-g', 'pixelHeight', file], { encoding: 'utf8' });
    const w = /pixelWidth:\s*(\d+)/.exec(out), h = /pixelHeight:\s*(\d+)/.exec(out);
    return w && h ? `${w[1]}x${h[1]}` : '?';
  } catch { return '?'; }
}

const converted = [];
sources.forEach((src, i) => {
  const index = startIndex + i;
  const name = `traveler_cover_${index}.jpg`;
  const dest = path.join(COVERS_DIR, name);
  try {
    // --resampleWidth only scales DOWN to this width, so an already-small
    // source is left alone rather than upscaled into mush.
    execFileSync('sips', [
      '-s', 'format', 'jpeg',
      '-s', 'formatOptions', String(JPEG_QUALITY),
      '--resampleWidth', String(TARGET_WIDTH),
      src, '--out', dest,
    ], { stdio: 'pipe' });
  } catch (e) {
    console.error(`  FAILED ${path.basename(src)}: ${e.message.trim().split('\n').pop()}`);
    return;
  }

  /* Native: an imageset inside Assets.xcassets. The catalog is a single
     folder reference in project.pbxproj, so imagesets added here need no
     Xcode project surgery at all — unlike the loose files in
     DiscoverContent/dest_photos, which each need four pbxproj entries. */
  const imageset = path.join(ASSETS_DIR, `traveler_cover_${index}.imageset`);
  fs.mkdirSync(imageset, { recursive: true });
  fs.copyFileSync(dest, path.join(imageset, name));
  fs.writeFileSync(path.join(imageset, 'Contents.json'), JSON.stringify({
    images: [
      { filename: name, idiom: 'universal', scale: '1x' },
      { idiom: 'universal', scale: '2x' },
      { idiom: 'universal', scale: '3x' },
    ],
    info: { author: 'xcode', version: 1 },
  }, null, 2) + '\n');

  const kb = Math.round(fs.statSync(dest).size / 1024);
  console.log(`  ${path.basename(src)}`);
  console.log(`      -> ${name}  ${dimsOf(dest)}  ${kb} KB${kb > WARN_KB ? '  (heavy — consider re-exporting)' : ''}`);
  converted.push({ src, index });
});

if (!converted.length) { console.error('Nothing converted; counts left alone.'); process.exit(1); }

/* ── Bump both counts ────────────────────────────────────────────────── */
const newCount = onDisk + converted.length;
fs.writeFileSync(LIB_JS, libSrc.replace(JS_COUNT_RE, `$1${newCount}`));
fs.writeFileSync(SWIFT, swiftSrc.replace(SWIFT_COUNT_RE, `$1${newCount}`));
console.log(`\ncount ${onDisk} -> ${newCount}  (lib/traveler-covers.js, TravelerCovers.swift)`);

/* ── Park the originals ──────────────────────────────────────────────────
   Only those that were sitting in the covers dir: anything served from
   there is deployed, and a 17 MB original next to its own 200 KB resize is
   pure waste. Moved, never deleted. */
const parked = [];
for (const { src } of converted) {
  if (path.dirname(src) !== COVERS_DIR) continue;
  fs.mkdirSync(SOURCE_PARK, { recursive: true });
  const target = path.join(SOURCE_PARK, path.basename(src));
  if (!fs.existsSync(target)) { fs.renameSync(src, target); parked.push(path.basename(src)); }
}
if (parked.length) {
  console.log(`\nMoved ${parked.length} full-resolution original(s) out of img/traveler-covers/`);
  console.log(`into ${path.relative(REPO, SOURCE_PARK)}/ — kept for re-cropping, but that folder`);
  console.log('is untracked and .vercelignore\'d, so they are no longer deployed.');
}

console.log('\nCovers are chosen by hashing each traveler\'s id, so changing the count');
console.log('reshuffles which photo each traveler gets. Harmless, but expected.');
