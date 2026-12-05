#!/usr/bin/env node
/**
 * Add photos to the Community Travelers cover gallery.
 *
 *   node scripts/add-traveler-covers.js ~/Desktop/new-photos
 *   node scripts/add-traveler-covers.js a.jpg b.png c.jpeg
 *   node scripts/add-traveler-covers.js --dry-run ~/Desktop/new-photos
 *
 * The gallery isn't a list of paths — discover.html builds it from a count
 * plus a naming convention:
 *
 *     Array.from({ length: 13 }, (_, i) => `img/traveler-covers/traveler_cover_${i + 1}.jpg`)
 *
 * so adding a photo means writing the next numbered file AND bumping that
 * count. Doing one without the other either 404s a cover or leaves the new
 * file unreferenced, which is exactly the kind of two-step nobody remembers
 * six months later. This does both.
 *
 * Source photos are whatever the camera/stock site gave you — the originals
 * in `img/community ` are 2-29 MB and up to 8256px wide. The target element
 * renders about 190px tall, so they get resized to 1000px wide JPEG
 * (100-300 KB), matching every existing cover.
 *
 * Uses sips, which ships with macOS — no dependency to install.
 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const REPO = path.resolve(__dirname, '..');
const COVERS_DIR = path.join(REPO, 'img/traveler-covers');
const DISCOVER = path.join(REPO, 'discover.html');
const TARGET_WIDTH = 1000;
const WARN_KB = 400;
const EXTS = new Set(['.jpg', '.jpeg', '.png', '.heic', '.webp', '.tif', '.tiff']);

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const inputs = args.filter(a => a !== '--dry-run');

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
    // Sorted so a numbered drop lands in a predictable order rather than
    // whatever order the filesystem happens to return.
    for (const name of fs.readdirSync(p).sort()) {
      if (EXTS.has(path.extname(name).toLowerCase())) sources.push(path.join(p, name));
    }
  } else if (EXTS.has(path.extname(p).toLowerCase())) {
    sources.push(p);
  } else {
    console.error(`Skipping (unsupported type): ${p}`);
  }
}
if (!sources.length) { console.error('No usable images found.'); process.exit(1); }

/* ── Find the next index ─────────────────────────────────────────────────
   Read it off disk rather than off the count in discover.html, so a file
   that exists but was never wired up can't be silently overwritten. */
const existing = fs.readdirSync(COVERS_DIR)
  .map(n => /^traveler_cover_(\d+)\.jpg$/.exec(n))
  .filter(Boolean)
  .map(m => parseInt(m[1], 10));
const startIndex = existing.length ? Math.max(...existing) + 1 : 1;

/* ── The count in discover.html ──────────────────────────────────────── */
// Lazy and length-bounded rather than [^)]*: the arrow function between the
// count and the filename contains parentheses — `(_, i) =>` — so a
// "anything but )" match never reaches traveler_cover_.
const COUNT_RE = /(Array\.from\(\{\s*length:\s*)(\d+)(\s*\}[\s\S]{0,120}?traveler_cover_)/;
const discoverSrc = fs.readFileSync(DISCOVER, 'utf8');
const countMatch = COUNT_RE.exec(discoverSrc);
if (!countMatch) {
  console.error('Could not find the TRAVELER_COVER_PHOTOS count in discover.html.');
  console.error('Expected something like: Array.from({ length: 13 }, ... traveler_cover_${i + 1}.jpg');
  process.exit(1);
}
const currentCount = parseInt(countMatch[2], 10);
if (currentCount !== startIndex - 1) {
  console.error(`Mismatch: discover.html says ${currentCount} covers, but ${startIndex - 1} exist on disk.`);
  console.error('Fix that before adding more, or the gallery will 404 or skip photos.');
  process.exit(1);
}

console.log(`${sources.length} image(s) -> traveler_cover_${startIndex}..${startIndex + sources.length - 1}.jpg`);
if (dryRun) {
  sources.forEach((s, i) => console.log(`  [dry] ${path.basename(s)} -> traveler_cover_${startIndex + i}.jpg`));
  console.log(`  [dry] discover.html: length ${currentCount} -> ${currentCount + sources.length}`);
  process.exit(0);
}

/* ── Resize ──────────────────────────────────────────────────────────── */
let written = 0;
sources.forEach((src, i) => {
  const index = startIndex + i;
  const dest = path.join(COVERS_DIR, `traveler_cover_${index}.jpg`);
  try {
    // --resampleWidth only ever scales down to this width; a source already
    // narrower than the target is left alone rather than upscaled into mush.
    execFileSync('sips', [
      '-s', 'format', 'jpeg',
      '-s', 'formatOptions', '80',
      '--resampleWidth', String(TARGET_WIDTH),
      src, '--out', dest,
    ], { stdio: 'pipe' });
  } catch (e) {
    console.error(`  FAILED ${path.basename(src)}: ${e.message.trim().split('\n').pop()}`);
    return;
  }
  const kb = Math.round(fs.statSync(dest).size / 1024);
  const dims = (() => {
    try {
      const out = execFileSync('sips', ['-g', 'pixelWidth', '-g', 'pixelHeight', dest], { encoding: 'utf8' });
      const w = /pixelWidth:\s*(\d+)/.exec(out), h = /pixelHeight:\s*(\d+)/.exec(out);
      return w && h ? `${w[1]}x${h[1]}` : '?';
    } catch { return '?'; }
  })();
  console.log(`  ${path.basename(src)} -> traveler_cover_${index}.jpg  ${dims}  ${kb} KB${kb > WARN_KB ? '  (heavy — consider re-exporting)' : ''}`);
  written++;
});

if (!written) { console.error('Nothing written; discover.html left alone.'); process.exit(1); }

/* ── Bump the count ──────────────────────────────────────────────────── */
const newCount = currentCount + written;
fs.writeFileSync(DISCOVER, discoverSrc.replace(COUNT_RE, `$1${newCount}$3`));
console.log(`discover.html: length ${currentCount} -> ${newCount}`);
console.log('\nNote: covers are assigned by `idx % length`, so changing the count');
console.log('reshuffles which photo each traveler gets. Harmless, but expected.');
