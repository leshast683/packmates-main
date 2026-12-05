#!/usr/bin/env node
//  Web <-> native parity check.
//
//  The native app is a hand-maintained port of the web packing engine, so
//  the two can silently drift: an item added to lib/packing-items.js but
//  not ItemDatabase.swift, a suggest condition tightened on one side only,
//  an airline fee updated in airlines.js alone. Nothing fails loudly when
//  that happens - the two clients just quietly disagree about what to
//  pack, which is exactly what a shared trip makes visible (two members,
//  two different item counts).
//
//  This exists because that drift was asserted rather than checked once,
//  and the assertion was wrong. Run it after touching either engine:
//
//      node packmates-native/Scripts/check_parity.js
//
//  Exits non-zero on any mismatch.

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..', '..');
const read = p => fs.readFileSync(path.join(ROOT, p), 'utf8');

const WEB_ITEMS    = 'lib/packing-items.js';
const NATIVE_ITEMS = 'packmates-native/PackmatesNative/Core/PackingEngine/ItemDatabase.swift';
const WEB_AIR      = 'airlines.js';
const NATIVE_AIR   = 'packmates-native/PackmatesNative/Core/Travel/AirlineData.swift';

let failures = 0;
const fail = msg => { console.log('  ' + msg); failures++; };
const section = name => console.log(`\n── ${name} ${'─'.repeat(Math.max(0, 56 - name.length))}`);

// ── Parsing ──────────────────────────────────────────────────────────
// The web DB is real JS, so it gets evaluated rather than regex-parsed -
// that way `suggest` closures can actually be *run* (see check 3).
const webSrc = read(WEB_ITEMS);
const { ITEM_DB } = new Function(webSrc + '; return { ITEM_DB };')();

// Native is parsed structurally. Category enum raw values map .beach ->
// "Beach" so both sides can be keyed by the same display name.
const natSrc = read(NATIVE_ITEMS);
const rawValues = {};
for (const m of natSrc.matchAll(/case (\w+) = "([^"]+)"/g)) rawValues[m[1]] = m[2];

const nativeItems = {};      // category -> name -> { shared, per, cond }
{
    const blocks = natSrc.split(/\(\.(\w+), \[/).slice(1);
    for (let i = 0; i < blocks.length; i += 2) {
        const cat = rawValues[blocks[i]];
        if (!cat) continue;
        const body = blocks[i + 1].split(']),')[0];
        nativeItems[cat] = {};
        const re = /PackingItem\(name: "([^"]+)"(?:, shared: (true))?(?:, per: \.(\w+))?, suggest: \{ (?:p|_), (?:g|_) in ([^}]+)\}\)/g;
        for (const m of body.matchAll(re)) {
            nativeItems[cat][m[1]] = { shared: !!m[2], per: m[3] || 'trip', cond: m[4] };
        }
    }
}

// Condition text is compared after normalising the two languages' purely
// syntactic differences - NOT their logic. `p.hot || p.beach` must still
// differ from `p.hot`.
const normCond = s => s
    .replace(/!==/g, '!=').replace(/===/g, '==')
    .replace(/'/g, '"')
    .replace(/\s+/g, ' ')
    .replace(/\bg (!=|==) /g, 'g$1')
    .trim();

// ── 1. Structure: same items, same shared/per flags ──────────────────
section('items');
{
    const cats = [...new Set([...Object.keys(ITEM_DB), ...Object.keys(nativeItems)])];
    let count = 0;
    for (const c of cats) {
        if (!ITEM_DB[c])      { fail(`category only in native: ${c}`); continue; }
        if (!nativeItems[c])  { fail(`category only in web: ${c}`); continue; }
        const sig = i => `${i.name}|shared=${!!i.shared}|per=${i.per || 'trip'}`;
        const web = ITEM_DB[c].map(sig);
        const nat = Object.entries(nativeItems[c]).map(([name, i]) => sig({ name, ...i }));
        count += web.length;
        web.filter(x => !nat.includes(x)).forEach(x => fail(`[${c}] web only:    ${x}`));
        nat.filter(x => !web.includes(x)).forEach(x => fail(`[${c}] native only: ${x}`));
    }
    if (!failures) console.log(`  OK — ${cats.length} categories, ${count} items identical`);
}

// ── 2. Suggest conditions match ──────────────────────────────────────
section('suggest conditions');
{
    const before = failures;
    let compared = 0;
    // Pulled from source text, not the evaluated closures: two different
    // conditions can agree on every profile this script happens to try,
    // so compare what was actually written.
    const webCond = {};
    for (const cm of webSrc.matchAll(/'([^']+)': \[([\s\S]*?)\n    \],/g)) {
        webCond[cm[1]] = {};
        const re = /\{ name: '([^']+)'[^}]*?suggest: (?:\(p, g\)|p) => ([^}]+?)(?:,?\s*\},|\s*\},)/g;
        for (const im of cm[2].matchAll(re)) webCond[cm[1]][im[1]] = normCond(im[2]);
    }
    for (const [cat, items] of Object.entries(webCond)) {
        for (const [name, wc] of Object.entries(items)) {
            const n = nativeItems[cat]?.[name];
            // A missing counterpart is a failure, not a skip - silently
            // skipping is how a parity check reports OK while lying.
            if (!n) { fail(`[${cat}] ${name}: missing in native`); continue; }
            compared++;
            if (wc !== normCond(n.cond)) {
                fail(`[${cat}] ${name}\n     web   : ${wc}\n     native: ${normCond(n.cond)}`);
            }
        }
    }
    if (failures === before) console.log(`  OK — ${compared} conditions identical`);
}

// ── 3. No item fires from a category whose condition isn't true ──────
//  A "Beach" header on a trip with no beach, a "Hiking" header on a
//  camping trip. Each category below asserts exactly one profile flag;
//  an item inside it must never fire when that flag is false.
section('cross-category leaks');
{
    const before = failures;
    const OWN = {
        // null = unconditional category, always shown, asserts nothing.
        'Essentials': null, 'Toiletries': null, 'Accessories': null,
        'Clothing': null, 'Shoes': null, 'Electronics': null,
        'Business Trip': 'business', 'Gym': 'gym', 'Beach': 'beach',
        'Swimming': 'swimming', 'Snow Sports': 'ski', 'Hiking': 'hiking',
        'Camping': 'camping', 'Rainy Weather': 'rainy',
        'Hot & Sunny Weather': 'hot', 'Snowy Weather': 'snowy',
        'Windy Weather': 'windy', 'Cold Weather': 'cold',
        'Night Out': 'nightOut', 'Baby': 'baby', 'Theme Park': 'themePark',
        'Festival': 'festival', 'Road Trip': 'roadTrip',
        'City Sightseeing': 'citySightseeing', 'Dining': 'dining',
        'Cruise': 'cruise',
    };
    const FLAGS = ['hot', 'cold', 'freezing', 'snowy', 'rainy', 'windy', 'beach', 'ski', 'hiking',
        'camping', 'swimming', 'gym', 'business', 'nightOut', 'baby', 'themePark',
        'festival', 'roadTrip', 'citySightseeing', 'dining', 'cruise',
        'isInternational', 'springAllergy', 'sarongDest'];
    // Implications buildTripProfile genuinely applies. Snow implies cold;
    // cold must never imply snow.
    // freezing => cold and snowy => freezing => cold, so Cold Weather items
    // testing `cold` alone are still honest when only `freezing` is set.
    const IMPLIES = {
        beach: ['hot', 'swimming'], ski: ['cold'],
        freezing: ['cold'], snowy: ['freezing', 'cold'],
    };

    for (const [cat, items] of Object.entries(ITEM_DB)) {
        const own = OWN[cat];
        if (own === undefined) { fail(`category not classified in OWN: ${cat}`); continue; }
        if (own === null) continue;
        for (const item of items) {
            // Labelled so a leak is reported once per item rather than once
            // per (flag, gender) pair that happens to trigger it.
            item: for (const g of ['male', 'female']) {
                for (const f of FLAGS) {
                    if (f === own) continue;
                    const p = Object.fromEntries(FLAGS.map(k => [k, false]));
                    p[f] = true;
                    (IMPLIES[f] || []).forEach(k => { p[k] = true; });
                    if (p[own]) continue;   // that flag forces own true anyway
                    let fired = false;
                    try { fired = item.suggest(p, g); } catch (e) { /* ignore */ }
                    if (fired) {
                        fail(`[${cat}] ${item.name} fires on '${f}' with ${own}=false`);
                        break item;
                    }
                }
            }
        }
    }
    if (failures === before) console.log('  OK — every item requires its own category');
}

// ── 4. Airline baggage data matches ──────────────────────────────────
section('airlines');
{
    const before = failures;
    const { PACKMATES_AIRLINES } = new Function(read(WEB_AIR) + '; return { PACKMATES_AIRLINES };')();
    const re = /AirlineInfo\(name: "([^"]+)", iata: "([^"]+)", carry: \.init\(dims: "([^"]+)", weight: "([^"]+)"\), checked: \.init\(weight: "([^"]+)", fee: "([^"]+)"\)\)/g;
    const nat = [...read(NATIVE_AIR).matchAll(re)]
        .map(m => ({ name: m[1], iata: m[2], dims: m[3], cw: m[4], kw: m[5], fee: m[6] }));

    if (PACKMATES_AIRLINES.length !== nat.length) {
        fail(`count differs — web ${PACKMATES_AIRLINES.length}, native ${nat.length}`);
    }
    for (const w of PACKMATES_AIRLINES) {
        const n = nat.find(x => x.iata === w.iata);
        if (!n) { fail(`missing in native: ${w.name} (${w.iata})`); continue; }
        const a = [w.name, w.carry.dims, w.carry.weight, w.checked.weight, w.checked.fee];
        const b = [n.name, n.dims, n.cw, n.kw, n.fee];
        if (JSON.stringify(a) !== JSON.stringify(b)) {
            fail(`[${w.iata}]\n     web   : ${a.join(' | ')}\n     native: ${b.join(' | ')}`);
        }
    }
    if (failures === before) console.log(`  OK — ${nat.length} carriers identical`);
}

console.log();
if (failures) {
    console.log(`PARITY FAILED — ${failures} problem(s)\n`);
    process.exit(1);
}
console.log('PARITY OK\n');
