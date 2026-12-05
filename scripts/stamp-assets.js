#!/usr/bin/env node
/**
 * Stamp every locally-hosted <script src> and <link href> in the site's
 * HTML with ?v=<content hash>.
 *
 *   node scripts/stamp-assets.js            # rewrite
 *   node scripts/stamp-assets.js --check    # fail if anything is unstamped
 *
 * WHY THIS EXISTS
 * packing-list.html shipped `packing-list.js?v=54` for months while that
 * file was edited over and over. The version was hand-written, so it only
 * changed when someone remembered — and nobody did. Browsers and the
 * Capacitor app's cache went on serving v54 no matter what was deployed,
 * so fix after fix landed on the server and never reached the app. Every
 * `curl` check passed, because curl was asking for a URL nothing had
 * cached. The symptom was a packing list rendering quantities that the
 * current code provably cannot produce.
 *
 * lib/packing-items.js was worse: no ?v= at all, so it cached on its own
 * schedule and could pair a fresh copy of one file with a stale copy of
 * another — two halves of the same engine disagreeing.
 *
 * A content hash can't drift, because it isn't a number anyone has to
 * remember to change.
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const REPO = path.resolve(__dirname, '..');
const check = process.argv.includes('--check');

/* Only same-origin, repo-relative assets. A CDN URL or an absolute path is
   someone else's cache policy. */
const ATTR_RE = /(<(?:script|link)\b[^>]*?\b(?:src|href)=")([^"'>]+?)(?:\?v=[^"]*)?(")/g;

const hashes = new Map();
function hashFor(rel) {
  if (hashes.has(rel)) return hashes.get(rel);
  const file = path.join(REPO, rel);
  let h = null;
  if (fs.existsSync(file) && fs.statSync(file).isFile()) {
    h = crypto.createHash('md5').update(fs.readFileSync(file)).digest('hex').slice(0, 8);
  }
  hashes.set(rel, h);
  return h;
}

const htmlFiles = fs.readdirSync(REPO).filter(f => f.endsWith('.html'));
let changed = 0;
const stale = [];

for (const name of htmlFiles) {
  const file = path.join(REPO, name);
  const src = fs.readFileSync(file, 'utf8');

  const out = src.replace(ATTR_RE, (match, head, url, tail) => {
    if (/^(https?:)?\/\//.test(url) || url.startsWith('/') || url.startsWith('data:')) return match;
    if (!/\.(js|css)$/.test(url)) return match;
    const h = hashFor(url);
    if (!h) return match;                       // referenced file doesn't exist
    const stamped = `${head}${url}?v=${h}${tail}`;
    if (stamped !== match) { stale.push(`${name}: ${url}`); }
    return stamped;
  });

  if (out !== src) {
    changed++;
    if (!check) fs.writeFileSync(file, out);
  }
}

if (check) {
  if (stale.length) {
    console.error(`${stale.length} asset reference(s) are unstamped or stale:`);
    stale.slice(0, 20).forEach(s => console.error('  ' + s));
    if (stale.length > 20) console.error(`  ...and ${stale.length - 20} more`);
    console.error('\nRun: node scripts/stamp-assets.js');
    process.exit(1);
  }
  console.log('All asset references carry a current content hash.');
} else {
  console.log(changed ? `Stamped ${stale.length} reference(s) across ${changed} file(s).`
                      : 'Nothing to stamp — all references already current.');
}
