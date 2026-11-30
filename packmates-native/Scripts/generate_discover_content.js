#!/usr/bin/env node
// Extracts discover.html's static demo content (DESTS, TRAVELERS, SHARED,
// BRIEF_FALLBACK, REAL_MEMBER_DESTS, REAL_MEMBER_COLORS) into JSON
// resources the native app bundles and loads via Codable at runtime.
//
//   node packmates-native/Scripts/generate_discover_content.js
//
// JSON, not generated Swift literal code: this content is extremely
// text-heavy (full day-by-day itineraries, 100+ packing items per demo
// trip, apostrophe-laden prose bios) — JSON.stringify's escaping is exact
// and risk-free, whereas hand-generating perfectly-escaped Swift string
// literals for this much prose is exactly the kind of thing that silently
// breaks on one unescaped apostrophe. Mirrors how item icon PNGs are
// already bundled as Resources, just JSON instead of images.
const fs = require('fs');
const path = require('path');

const SCRIPTS_DIR = __dirname;
const NATIVE_DIR = path.join(SCRIPTS_DIR, '..');
const REPO = path.join(NATIVE_DIR, '..');
const OUT_DIR = path.join(NATIVE_DIR, 'PackmatesNative/Resources/DiscoverContent');

const html = fs.readFileSync(path.join(REPO, 'discover.html'), 'utf8');

// Extracts `const NAME = <literal>;` by bracket-matching from the first
// '[' or '{' after '=' to its balanced close, ignoring brackets inside
// string literals (single/double quoted, with \' \" escape awareness).
function extractLiteral(varName) {
  const declIdx = html.indexOf(`const ${varName} =`);
  if (declIdx === -1) throw new Error(`Could not find "const ${varName} ="`);
  const startIdx = html.indexOf('=', declIdx) + 1;
  let i = startIdx;
  while (/\s/.test(html[i])) i++;
  const openChar = html[i];
  const closeChar = openChar === '[' ? ']' : '}';
  if (openChar !== '[' && openChar !== '{') throw new Error(`Unexpected literal start for ${varName}: ${openChar}`);

  let depth = 0;
  let inString = null; // "'" or '"' while inside a string literal
  let literalStart = i;
  for (; i < html.length; i++) {
    const c = html[i];
    const prev = html[i - 1];
    if (inString) {
      if (c === inString && prev !== '\\') inString = null;
      continue;
    }
    if (c === "'" || c === '"') { inString = c; continue; }
    if (c === openChar) depth++;
    else if (c === closeChar) {
      depth--;
      if (depth === 0) { i++; break; }
    }
  }
  const literalText = html.slice(literalStart, i);
  return new Function('return ' + literalText)();
}

fs.mkdirSync(OUT_DIR, { recursive: true });

function write(name, data) {
  fs.writeFileSync(path.join(OUT_DIR, `${name}.json`), JSON.stringify(data, null, 2));
  const count = Array.isArray(data) ? data.length : Object.keys(data).length;
  console.log(`${name}.json: ${count} top-level entries`);
}

write('destinations', extractLiteral('DESTS'));
write('travelers', extractLiteral('TRAVELERS'));
write('shared_trips', extractLiteral('SHARED'));
write('brief_fallback', extractLiteral('BRIEF_FALLBACK'));
write('real_member_dests', extractLiteral('REAL_MEMBER_DESTS'));
write('real_member_colors', extractLiteral('REAL_MEMBER_COLORS'));
