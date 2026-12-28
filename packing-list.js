// ═══════════════════════════════════════════════════════════════
//  STATE
// ═══════════════════════════════════════════════════════════════
const tripData    = JSON.parse(localStorage.getItem('currentTrip') || '{}');
const profile     = buildTripProfile(tripData);
// Every suggested item used to default to qty 1 no matter how many
// travelers were on the trip (clamped 1-100 the same way newTrip.html
// clamps the travelers input itself) - a 2-traveler, 5-day trip still
// showed "x1" on everything until someone manually bumped each one.
// Defaulting to the traveler count is a reasonable one-per-person guess
// for a shared packing list; it's still just a default; +/- adjusts it.
// Items flagged `shared: true` in lib/packing-items.js (a tripod, a
// first aid kit, baby gear, car-trip gear, etc.) are the opposite case -
// communal group gear nobody expects one-per-person, which used to show
// "x4" for a 4-traveler trip just like everything else. `item` is
// undefined for a custom (user-typed) item, which falls back to the
// traveler-count guess same as before - there's no way to know if a
// custom item is meant to be shared.
// `cat` is needed because AI quantity hints are keyed "Category::Name"
// (see aiHints below); without it an adjusted quantity can't be looked up.
// hintedQtyFor falls straight back to defaultQtyFor when there's no hint,
// so a trip that was never refined behaves exactly as before.
function defaultQty(item, cat) {
    if (!item) return defaultQtyFor(item, tripData);
    return hintedQtyFor(item, tripData, cat, aiHints);
}

/* ── AI hints ────────────────────────────────────────────────────────
   Quantity adjustments and destination-specific items from
   /api/packing-hints, stored once per trip in trip_packing_hints and read
   by every member, so a shared trip can't show two people different
   numbers. Null until loadAiHints() resolves — and null is a perfectly
   good steady state: no refinement, a failed fetch and an offline client
   all render the deterministic list unchanged. */
let aiHints      = null;
let aiHintsStale = false;   // trip edited since the hints were generated
const userGender  = (() => { try { return (Auth?.getSession?.()?.gender) || JSON.parse(localStorage.getItem('pm_session') || 'null')?.gender || 'nonbinary'; } catch { return 'nonbinary'; } })();
/* A SOLO trip's suggested set should reflect the one person actually
   packing it - their own gender, same as always. A trip genuinely
   SHARED with other real members has to show BOTH a male and a female
   traveler's gender-specific items together (dresses AND a suit, say),
   not whichever one person's own profile gender happens to be viewing
   it - otherwise two people looking at "the same list" see different
   item counts. listGender starts at userGender (solo default) and
   initRealtimeCollab() below flips it to SHARED_LIST_GENDER (lib/
   packing-items.js's sentinel for that male+female union) the moment
   it learns this trip actually has other real members, re-rendering
   once that's known - there's no synchronous way to know membership
   before the very first paint. userGender itself still personalizes
   which ICON/gender badge an individual item shows (buildItemRow
   below) regardless of listGender - that's purely cosmetic either way.
   _suggestForList/_couldEverSuggestForList below read listGender's
   CURRENT value every time they're called (a `let`, not re-captured),
   so the one re-render after upgrading it is all that's needed. */
const _sharedKey = 'pm_trip_shared_' + (tripData.id || tripData.inviteCode || '');
/* Caches the RESOLVED list gender, not merely "is shared". Caching the
   boolean meant every reload of a shared trip painted the full male+
   female union first and corrected itself once the member fetch came
   back — a visible jump from 107 to 90. The legacy '1' value still reads
   as the union so an older cache degrades to the old behaviour rather
   than to a wrong gender. */
function _cachedListGender() {
    try {
        const raw = localStorage.getItem(_sharedKey);
        if (!raw) return null;
        if (raw === '1') return SHARED_LIST_GENDER;
        return (raw === 'male' || raw === 'female' || raw === SHARED_LIST_GENDER) ? raw : null;
    } catch { return null; }
}
function _cacheListGender(v) {
    try { v ? localStorage.setItem(_sharedKey, v) : localStorage.removeItem(_sharedKey); } catch {}
}
let listGender = _cachedListGender() || userGender;
/* The union only has to be as wide as the people actually on the trip.
   get_trip_member_profiles returns each member's gender, so an all-male
   trip gets the male list and an all-female one the female list —
   unioning both put a Dress and a Makeup Bag on a list for two men, and
   made this page say 107 where the native app said 90 for the same trip.
   Mixed, or ANYONE whose gender is unknown (never set, or a project that
   hasn't run the migration that added the column), falls back to the
   union: an unknown member might be the one who needs the item. */
function _sharedGenderFor(members) {
    const genders = new Set();
    for (const m of members) {
        const g = (m.gender || '').toLowerCase();
        if (g !== 'male' && g !== 'female') return SHARED_LIST_GENDER;
        genders.add(g);
    }
    // The RPC can omit the caller on an un-migrated project; make sure the
    // viewer's own gender is always represented.
    if (userGender === 'male' || userGender === 'female') genders.add(userGender);
    return genders.size === 1 ? [...genders][0] : SHARED_LIST_GENDER;
}
function _suggestForList(item, profile) {
    return listGender === SHARED_LIST_GENDER ? itemSuggestedForSharedList(item, profile) : item.suggest(profile, listGender);
}
function _couldEverSuggestForList(item) {
    return listGender === SHARED_LIST_GENDER
        ? (_couldEverSuggest(item, 'male') || _couldEverSuggest(item, 'female'))
        : _couldEverSuggest(item, listGender);
}
/* "Could this item EVER be suggested" check (renderList()'s pre-filter
   below, and getItemGender() further down) - a single "every flag true"
   synthetic profile (_ALL_P) seemed like a reasonable stand-in for "any
   possible trip" but silently breaks any item whose suggest() requires a
   flag to be FALSE: an AND of negated conditions (e.g. Jeans' `!p.hot &&
   !p.beach`) evaluates to false when every flag is forced true, making
   those items permanently unsuggestable - not just missing a flag (that
   was the earlier Passport/Allergy Medication/Sarong bug), but wrong for
   Jeans, Hoodie, Jacket, Leather Jacket, Platform Boots, Heels, and
   Ballet Flats too. Checking against both an all-true AND an all-false
   synthetic profile covers positive conditions, negated conditions, and
   any OR-mix of the two - an item only needs to be reachable at one
   extreme to prove it's reachable at all. (Robe's `suggest: p => false`
   is correctly still unreachable either way - it's deliberately
   disabled, not a bug.) */
const _ALL_P = { hot:true, cold:true, freezing:true, bitterCold:true, beach:true, gym:true, business:true, hiking:true, camping:true, rainy:true, swimming:true, ski:true, snowy:true, windy:true, citySightseeing:true, dining:true, nightOut:true, baby:true, themePark:true, festival:true, roadTrip:true, cruise:true, isInternational:true, springAllergy:true, sarongDest:true };
const _ALL_P_FALSE = Object.fromEntries(Object.keys(_ALL_P).map(k => [k, false]));
function _couldEverSuggest(item, gender) {
    if (item.suggest(_ALL_P, gender) || item.suggest(_ALL_P_FALSE, gender)) return true;
    /* The two extremes above cover positive conditions and AND-of-negations
       (Jeans' `!hot && !beach`), but NOT a mixed one like Coat's
       `cold && !freezing`: all-true fails on `!freezing`, all-false fails
       on `cold`. Such an item looked permanently unsuggestable and was
       filtered out of the list entirely — on a trip where it was exactly
       the right thing to pack. Probing each flag on its own catches that
       whole shape. */
    for (const f of Object.keys(_ALL_P)) {
        if (item.suggest({ ..._ALL_P_FALSE, [f]: true }, gender)) return true;
    }
    return false;
}
function getItemGender(cat, name) {
    const item = (ITEM_DB[cat] || []).find(i => i.name === name);
    if (!item) return null;
    const forMale   = _couldEverSuggest(item, 'male');
    const forFemale = _couldEverSuggest(item, 'female');
    if (forMale && !forFemale) return 'male';
    if (!forMale && forFemale) return 'female';
    return null;
}

// City banner image
const cityBanner = document.getElementById('cityBanner');

function applyHeroBanner(url) {
    if (!cityBanner || !url) return;
    cityBanner.style.backgroundImage = `url('${url}')`;
    cityBanner.classList.add('has-image');
    document.querySelector('body > main')?.classList.add('has-city-banner');
}

async function fetchAndCacheCityImage(dest) {
    try {
        const PEXELS_KEY = 'vnk5OqRIBUtBdRV9LUp1oaAn2QiAB5lO0HL8GwM5WrRRQZt5GOaFlVIq';
        const res  = await fetch(
            `https://api.pexels.com/v1/search?query=${encodeURIComponent(dest)}+city+travel&orientation=landscape&per_page=5&size=large`,
            { headers: { Authorization: PEXELS_KEY } }
        );
        const data = await res.json();
        const url  = data.photos?.[0]?.src?.large || null;
        if (url) {
            // Save back to trip so next load is instant
            const saved = JSON.parse(localStorage.getItem('currentTrip') || '{}');
            saved.imageUrl = url;
            localStorage.setItem('currentTrip', JSON.stringify(saved));
        }
        return url;
    } catch { return null; }
}

if (tripData.imageUrl) {
    applyHeroBanner(tripData.imageUrl);
} else if (tripData.destination) {
    fetchAndCacheCityImage(tripData.destination).then(applyHeroBanner);
}

const destination = tripData.destination || 'Trip';
const fromDate    = tripData.fromDate    || '';
const toDate      = tripData.toDate      || '';
const travelers   = tripData.travelers   || 1;

function formatDate(d) {
    if (!d) return '';
    const [y, m, day] = d.split('-');
    return `${parseInt(m)}/${parseInt(day)}/${y}`;
}
function tripDays(from, to) {
    if (!from || !to) return null;
    return Math.max(1, Math.round((new Date(to) - new Date(from)) / 86400000) + 1);
}

const days = tripDays(fromDate, toDate);

// getItemKey provided by lib/packing-items.js

// Per-trip pack state lives under pm_pack_${tripId}
const _PACK_KEY = tripData.id ? `pm_pack_${tripData.id}` : null;
const _packRaw  = _PACK_KEY ? JSON.parse(localStorage.getItem(_PACK_KEY) || '{}') : {};
// itemState: { "Cat::Item": { packed: bool, qty: number } }
let itemState   = _packRaw.itemState   || {};
// dismissed: Set of keys the user deleted from suggestions
let dismissed   = new Set(_packRaw.dismissed   || []);
// customItems: { category: [name, ...] }  — user-added
let customItems = _packRaw.customItems || {};
// finished: user tapped "Finish Packing" — list view collapses to packed-only
let finished    = _packRaw.finished || false;

function saveState() {
    if (!_PACK_KEY) return;
    /* totalSuggested lets other pages (dashboard widget, notifications)
       show accurate packing progress without needing the full ITEM_DB
       suggestion engine loaded — they just read this instead of counting
       itemState's own keys, which only ever contains items someone has
       actually clicked (so checking even 1 of 40 suggested items would
       otherwise look like "100% packed"). */
    const state = { itemState, dismissed: [...dismissed], customItems, finished, totalSuggested: getSuggestedKeys().length };
    localStorage.setItem(_PACK_KEY, JSON.stringify(state));
    /* Sync to Supabase via DB layer (debounced inside DB.savePackState) */
    if (typeof DB !== 'undefined' && tripData.id) {
        DB.savePackState(tripData.id, state);
    }
}

// ── Header ──
document.getElementById('packingListTitle').textContent = tr('pack.pageTitle', { destination });
const metaParts = [];
if (fromDate && toDate) metaParts.push(`${formatDate(fromDate)} – ${formatDate(toDate)}`);
if (days)               metaParts.push(tr(days === 1 ? 'pack.daySingular' : 'pack.dayPlural', { count: days }));
metaParts.push(tr(travelers === 1 ? 'newTrip.travelerCountSingular' : 'newTrip.travelerCountPlural', { count: travelers }));
const metaEl = document.getElementById('packingSummaryMeta');
if (metaEl) metaEl.textContent = metaParts.join(' · ');

// ── Profile badge ──
const profileBadges = [];
function _act(img, label) {
    return `<span class="pb-chip"><img class="pb-icon" src="img/${img}" alt="">${label}</span>`;
}
function _txt(label) {
    return `<span class="pb-chip pb-chip--weather">${label}</span>`;
}
if (profile.hot)             profileBadges.push(_act('weather_warm.png',  tr('pack.badge.warm')));
if (profile.cold)            profileBadges.push(_act('weather_cold.png',  tr('pack.badge.cold')));
if (profile.snowy)           profileBadges.push(_act('weather_snowy.png', tr('pack.badge.snowy')));
if (profile.rainy)           profileBadges.push(_act('weather_rainy.png', tr('pack.badge.rainy')));
if (profile.windy)           profileBadges.push(_act('weather_windy.png', tr('pack.badge.windy')));
if (profile.beach)           profileBadges.push(_act('activity_beach.png',       tr('pack.badge.beach')));
if (profile.ski)             profileBadges.push(_act('activity_snowsports.png',  tr('pack.badge.ski')));
if (profile.hiking)          profileBadges.push(_act('activity_hiking.png',      tr('pack.badge.hiking')));
if (profile.camping)         profileBadges.push(_act('activity_camping.png',     tr('pack.badge.camping')));
if (profile.swimming)        profileBadges.push(_act('activity_swimming.png',    tr('pack.badge.swimming')));
if (profile.gym)             profileBadges.push(_act('activity_gym.png',         tr('pack.badge.gym')));
if (profile.business)        profileBadges.push(_act('activity_business.png',    tr('pack.badge.business')));
if (profile.nightOut)        profileBadges.push(_act('activity_nightout.png',    tr('pack.badge.nightOut')));
if (profile.baby)            profileBadges.push(_act('activity_baby.png',        tr('pack.badge.baby')));
if (profile.themePark)       profileBadges.push(_act('activity_themepark.png',   tr('pack.badge.themePark')));
if (profile.festival)        profileBadges.push(_act('activity_festival.png',    tr('pack.badge.festival')));
if (profile.roadTrip)        profileBadges.push(_act('activity_roadtrip.png',    tr('pack.badge.roadTrip')));
if (profile.citySightseeing) profileBadges.push(_act('activity_sightseeing.png', tr('pack.badge.sightseeing')));
if (profile.dining)          profileBadges.push(_act('activity_dining.png',      tr('pack.badge.dining')));
if (profile.cruise)          profileBadges.push(_act('activity_cruise.png',      tr('pack.badge.cruise')));

// ── Count helpers ──
// ALWAYS_SUGGEST_CATS provided by lib/packing-items.js

function getSuggestedKeys() {
    return getSuggestedItemKeys({ profile, userGender: listGender, dismissed, customItems });
}

function updateCounts() {
    const all    = getSuggestedKeys();
    const packed = all.filter(k => itemState[k]?.packed).length;
    const left   = all.length - packed;
    // Percentage is based on all suggested keys (profile-matched, not dismissed)
    // but we also factor in dismissed count so artificially small lists don't show 100%
    const dismissedSuggestedCount = (() => {
        let n = 0;
        Object.entries(ITEM_DB).forEach(([cat, items]) => {
            items.forEach(item => {
                if (_suggestForList(item, profile) && dismissed.has(getItemKey(cat, item.name))) n++;
            });
        });
        return n;
    })();
    const totalForPct = all.length + dismissedSuggestedCount;
    const pct = PackingMath.calcPackedPct(packed, totalForPct);

    const packedEl   = document.getElementById('packedCount');
    const totalEl    = document.getElementById('totalCount');
    const unpackedEl = document.getElementById('unpackedCount');
    const fillEl     = document.getElementById('progressFill');
    const pctEl      = document.getElementById('progressPct');

    if (packedEl)   packedEl.textContent   = packed;
    if (totalEl)    totalEl.textContent    = all.length;
    if (unpackedEl) unpackedEl.textContent = left;
    if (fillEl)     fillEl.style.width     = pct + '%';
    if (pctEl)      pctEl.textContent      = pct + '%';

    // Show dismissed bar when items have been hidden
    const dismissedBar = document.getElementById('dismissedBar');
    const dismissedCountEl = document.getElementById('dismissedCount');
    if (dismissedBar) {
        if (dismissedSuggestedCount > 0) {
            dismissedBar.style.display = 'block';
            if (dismissedCountEl) dismissedCountEl.textContent = dismissedSuggestedCount;
        } else {
            dismissedBar.style.display = 'none';
        }
    }

    // Finish banner: only show when all ACTIVE items are packed
    const finishEl  = document.getElementById('finishPackingBanner');
    const titleEl   = document.getElementById('finishBannerTitle');
    const subEl     = document.getElementById('finishBannerSub');
    const btnEl     = document.getElementById('finishBannerBtn');
    if (finishEl) {
        const allActivePacked = all.length > 0 && left === 0;
        finishEl.classList.toggle('pl-finish-banner--visible', allActivePacked);
        if (allActivePacked && dismissedSuggestedCount > 0) {
            if (titleEl) titleEl.textContent = tr('pack.finish.allVisiblePackedTitle');
            if (subEl)   subEl.textContent   = tr(dismissedSuggestedCount === 1 ? 'pack.finish.hiddenSingular' : 'pack.finish.hiddenPlural', { count: dismissedSuggestedCount });
            if (btnEl) { btnEl.textContent = tr('pack.finish.restoreHidden'); btnEl.onclick = restoreDismissed; }
        } else {
            if (titleEl) titleEl.textContent = tr('pack.finish.allPackedTitle');
            if (subEl)   subEl.textContent   = tr('pack.finish.allPackedSub');
            if (btnEl) { btnEl.innerHTML = `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><path d="M5 12h14"/><path d="M12 5l7 7-7 7"/></svg> ${tr('pack.backToTrip')}`; btnEl.onclick = () => window.top.location.href = 'tripPreview.html'; }
        }
    }

    if (_PACK_KEY) {
        try {
            const raw = JSON.parse(localStorage.getItem(_PACK_KEY) || '{}');
            raw.suggestedTotal  = all.length;
            raw.totalSuggested  = totalForPct; // full count (includes dismissed)
            /* The other half of "X of Y". Every other page counted X as
               "every entry in itemState that is packed", which is a
               different set from the suggested keys Y is counted over:
               itemState also holds items a trip edit stopped suggesting.
               So the dashboard and Profile could report more packed than
               the list has to pack. This is the number this page shows. */
            raw.packedCount     = packed;
            localStorage.setItem(_PACK_KEY, JSON.stringify(raw));
        } catch(e) {}
    }
    updateFinishBar(packed, all.length);
    _broadcastState();
    _broadcastPackUpdate();
}

// ── Finish Packing ──
function updateFinishBar(packedCount, totalCount) {
    const bar   = document.getElementById('finishFixedBar');
    const title = document.getElementById('finishFixedTitle');
    const sub   = document.getElementById('finishFixedSub');
    const label = document.getElementById('finishFixedBtnLabel');
    if (!bar) return;

    // Only worth prompting "ready to finish?" once packing is mostly done -
    // stays hidden below 75% (still shown once finished, regardless of
    // percentage, so "Edit List" remains reachable).
    const pct = PackingMath.calcPackedPct(packedCount, totalCount);
    bar.style.display = (finished || pct >= 75) ? '' : 'none';

    bar.classList.toggle('pl-finish-fixed-bar--done', finished);
    if (finished) {
        if (title) title.textContent = tr('pack.finish.completeTitle');
        if (sub)   sub.textContent   = tr(packedCount === 1 ? 'pack.finish.packedSummarySingular' : 'pack.finish.packedSummaryPlural', { count: packedCount });
        if (label) label.textContent = tr('pack.finish.editList');
    } else {
        if (title) title.textContent = tr('pack.finish.readyTitle');
        if (sub)   sub.textContent   = tr('pack.finish.progressSummary', { packed: packedCount, total: totalCount });
        if (label) label.textContent = tr('pack.finish.finishBtn');
    }

    // Editing controls (filters, search, add item) only make sense while
    // actively packing — once finished the list is a read-mostly packed-only
    // summary, and "Edit List" is the way back into full editing mode.
    const controls = document.querySelector('.pl-controls');
    const addBtn   = document.getElementById('openAddItemModal');
    if (controls) controls.style.display = finished ? 'none' : '';
    if (addBtn)   addBtn.style.display   = finished ? 'none' : '';
}

function setFinished(val) {
    finished = val;
    saveState();
    renderList();
    updateCounts();
}

document.getElementById('finishPackingBtn')?.addEventListener('click', () => setFinished(!finished));

function restoreDismissed() {
    dismissed.clear();
    saveState();
    renderList();
    updateCounts();
}

// ── Render ──
let currentFilter  = 'all';
let showAllItems   = false;
let currentSearch  = '';

// PACKING_ICONS, CAT_FALLBACK_ICONS, getItemIcon — see packing-icons.js


function buildItemRow(cat, name, isCustom) {
    const key     = getItemKey(cat, name);
    const dbItem  = isCustom ? null : (ITEM_DB[cat] || []).find(i => i.name === name);
    // An AI-added item has no ITEM_DB entry, so its quantity and icon come
    // from the stored hint rather than the catalogue.
    const aiAdded = cat === AI_HINT_CATEGORY
        ? [...hintAddedItems(aiHints), ...hintMaybeItems(aiHints)].find(a => a.name === name)
        : null;
    /* Math.max(1, ...) because a quantity of 0 is meaningless on a packing
       list and must never render. Neither +/- button can produce one (both
       floor at 1), but itemState is persisted, shared with the native app
       and merged from other trip members, so a stored 0 from any older
       client would otherwise show as "x0" forever. */
    const stored  = itemState[key];
    const state   = stored
        ? { packed: stored.packed, qty: Math.max(1, stored.qty || 1) }
        : { packed: false, qty: aiAdded ? aiAdded.qty : defaultQty(dbItem, cat) };
    const packed  = state.packed;

    const article = document.createElement('article');
    article.className = `packing-item${packed ? ' packing-item--packed' : ''}`;
    article.dataset.status = packed ? 'packed' : 'not-packed';

    // getItemIcon's ~280 substring rules only know catalogue names, so an
    // AI-added item would fall through to the generic fallback. The server
    // made the model pick an icon from PACKING_ICONS and rejected anything
    // outside that set, so this key is always real artwork.
    const iconSvg = (aiAdded && PACKING_ICONS[aiAdded.icon])
        || getItemIcon(name, cat, userGender);
    const itemGender = isCustom ? null : (getItemGender(cat, name) || getIconGenderMark(name, userGender));
    const iconStyle = itemGender === 'male'
        ? ' style="background:rgba(59,130,246,0.12);border-color:rgba(59,130,246,0.25);"'
        : itemGender === 'female'
        ? ' style="background:rgba(236,72,153,0.1);border-color:rgba(236,72,153,0.22);"'
        : '';
    const genderBadge = itemGender === 'male'
        ? '<span class="pl-gender-badge pl-gender-badge--male">♂</span>'
        : itemGender === 'female'
        ? '<span class="pl-gender-badge pl-gender-badge--female">♀</span>'
        : '';

    /* The AI's reason for a quantity used to render as a purple chip on
       every adjusted row. In practice that was a wall of truncated purple
       text down the whole list — the numbers are the useful part, the
       justification is noise. Hints still apply; they just apply quietly. */
    article.innerHTML = `
        <button class="packing-check${packed ? ' packing-check--checked' : ''}" aria-label="${packed ? tr('pack.markUnpacked') : tr('pack.markPacked')}"></button>
        <div class="pl-item-icon-wrap"${iconStyle}>${iconSvg}</div>
        <div class="packing-item-content">
            <div class="packing-item-top">
                <h3 class="packing-item-name" style="${packed ? 'text-decoration:line-through;color:#99a8b4;' : ''}">${escapeHtml(tItem(name))}</h3>
                <div style="display:flex;align-items:center;gap:5px;">
                    <button class="qty-btn" data-key="${key}" data-delta="-1" style="width:18px;height:18px;border-radius:50%;border:1px solid #cdd6de;background:#f7fafc;cursor:pointer;font-size:0.75rem;display:inline-flex;align-items:center;justify-content:center;padding:0;flex-shrink:0;">−</button>
                    <span class="packing-quantity qty-display" data-key="${key}">x${state.qty}</span>
                    <button class="qty-btn" data-key="${key}" data-delta="1" style="width:18px;height:18px;border-radius:50%;border:1px solid #cdd6de;background:#f7fafc;cursor:pointer;font-size:0.75rem;display:inline-flex;align-items:center;justify-content:center;padding:0;flex-shrink:0;">+</button>
                    <button class="dismiss-btn" data-key="${key}" data-cat="${escapeHtml(cat)}" data-name="${escapeHtml(name)}" title="${tr('pack.deleteItem')}" style="width:18px;height:18px;border-radius:50%;border:none;background:#fdecea;cursor:pointer;font-size:0.7rem;display:inline-flex;align-items:center;justify-content:center;padding:0;flex-shrink:0;color:#c0392b;">✕</button>
                </div>
            </div>
            <div class="packing-item-meta">
                ${genderBadge}<span class="packing-tag">${escapeHtml(tCategory(cat))}</span>
                <span class="packing-status ${packed ? 'packing-status--packed' : 'packing-status--not-packed'}">${packed ? tr('pack.status.packed') : tr('pack.status.unpacked')}</span>
            </div>
        </div>`;

    // Toggle packed - both the checkbox and the item's own icon do this,
    // so packing an item doesn't require aiming for the smaller checkbox.
    const togglePacked = () => {
        const cur = itemState[key] || { packed: false, qty: aiAdded ? aiAdded.qty : defaultQty(dbItem, cat) };
        cur.packed = !cur.packed;
        itemState[key] = cur;
        saveState();
        renderList();
        updateCounts();
        // Trigger milestone notifications after state changes
        if (window.Notify) setTimeout(() => Notify.checkTrip(), 0);
        if (window.BadgeLevels) {
            setTimeout(() => {
                BadgeLevels.checkBadgeLevelUp();
                // Profile's level bar reads lifetime items-packed fresh on
                // every real page load already - this only matters for the
                // native-app tab shell (lib/app-shell.js), which keeps
                // Profile's iframe alive in the background and would
                // otherwise go on showing whatever tier it had at its last
                // load until the next full reload. No-ops entirely outside
                // that shell (plain web, or Profile's tab never preloaded).
                try { window.top?.PmAppShell?.broadcast?.('loadStreakAndLevel'); } catch (e) {}
            }, 0);
        }
    };
    article.querySelector('.packing-check').addEventListener('click', togglePacked);
    article.querySelector('.pl-item-icon-wrap').addEventListener('click', togglePacked);

    // Qty buttons
    article.querySelectorAll('.qty-btn').forEach(btn => {
        btn.addEventListener('click', e => {
            e.stopPropagation();
            const cur = itemState[btn.dataset.key] || { packed: false, qty: aiAdded ? aiAdded.qty : defaultQty(dbItem, cat) };
            cur.qty = Math.max(1, (cur.qty || 1) + parseInt(btn.dataset.delta));
            itemState[btn.dataset.key] = cur;
            saveState();
            document.querySelectorAll(`.qty-display[data-key="${btn.dataset.key}"]`)
                .forEach(el => el.textContent = `x${cur.qty}`);
        });
    });

    // Dismiss (delete) button (not shown for Essentials / Electronics)
    const dismissBtn = article.querySelector('.dismiss-btn');
    if (!dismissBtn) return article;
    dismissBtn.addEventListener('click', e => {
        e.stopPropagation();
        const k = e.currentTarget.dataset.key;
        dismissed.add(k);
        // Also remove from custom items if it was custom
        const cat2  = e.currentTarget.dataset.cat;
        const name2 = e.currentTarget.dataset.name;
        if (customItems[cat2]) {
            customItems[cat2] = customItems[cat2].filter(n => n !== name2);
            if (!customItems[cat2].length) delete customItems[cat2];
        }
        saveState();
        renderList();
        updateCounts();
    });

    return article;
}

function buildCategorySection(cat, itemEntries) {
    // itemEntries: [{ name, isSuggested }]
    const filtered = itemEntries.filter(({ name, isSuggested }) => {
        if (currentSearch) {
            if (!name.toLowerCase().includes(currentSearch)) return false;
        } else {
            if (!isSuggested && !showAllItems) return false;
        }
        const key    = getItemKey(cat, name);
        const packed = itemState[key]?.packed || false;
        if (finished) return packed;
        if (currentFilter === 'packed')     return packed;
        if (currentFilter === 'not-packed') return !packed;
        return true;
    });
    if (!filtered.length) return null;

    const section = document.createElement('div');
    section.className = 'packing-category-section';

    const hasSuggested = filtered.some(e => e.isSuggested);
    section.innerHTML = `
        <div class="packing-category-header">
            ${hasSuggested ? '<span class="suggested-dot"></span>' : ''}
            ${escapeHtml(tCategory(cat))}
            ${hasSuggested ? `<span class="packing-suggested-badge">${tr('pack.suggestedBadge')}</span>` : ''}
        </div>`;

    filtered.forEach(({ name }) => {
        const row = buildItemRow(cat, name, false);
        section.appendChild(row);
    });
    return section;
}

// Render the "Adapted for your trip" banner once into its stable container
(function initProfileBanner() {
    const wrap = document.getElementById('profileBannerWrap');
    if (!wrap || !profileBadges.length) return;
    wrap.innerHTML = `<div class="packing-suggested-banner"><span class="pb-title">${tr('pack.adaptedForTrip')}</span><div class="pb-badges">${profileBadges.join('')}</div></div>`;
})();

function renderList() {
    currentSearch = (document.getElementById('plSearch')?.value || '').toLowerCase().trim();
    const body = document.getElementById('packingListBody');
    body.innerHTML = '';

    // Build per-category entries
    const seenSuggestedNames = new Set();
    Object.entries(ITEM_DB).forEach(([cat, dbItems]) => {
        const entries = dbItems
            .filter(item => {
                if (!_couldEverSuggestForList(item)) return false;
                const key = getItemKey(cat, item.name);
                // Essentials & Electronics always count as suggested even if dismissed
                // Every category is deletable now — see ALWAYS_SUGGEST_CATS in
                // lib/packing-items.js. This used to OR in `alwaysCat`, which
                // kept a deleted Passport or Laptop on the list.
                const isSugg = _suggestForList(item, profile) && !dismissed.has(key);
                if (!isSugg) return showAllItems || !!currentSearch;
                // Deduplicate suggested items by name across categories
                const normName = item.name.toLowerCase().trim();
                if (seenSuggestedNames.has(normName)) return false;
                seenSuggestedNames.add(normName);
                return true;
            })
            .map(item => ({
                name: item.name,
                isSuggested: _suggestForList(item, profile) && !dismissed.has(getItemKey(cat, item.name))
            }));

        if (!entries.length) return;

        // For non-suggested items shown via "show all", mark them
        const section = buildCategorySection(cat, entries);
        if (section) body.appendChild(section);
    });

    /* AI-added, destination-specific items. Rendered in their own section
       rather than mixed into a catalogue category so it's always obvious
       which items the engine suggested and which a model proposed — and so
       they can never be caught by the dedupe-by-name pass above or by
       ALWAYS_SUGGEST_CATS. */
    const aiSection = (cat, items, title, tag) => {
        const visible = items
            .filter(a => !dismissed.has(getItemKey(cat, a.name)))
            .filter(a => !currentSearch || a.name.toLowerCase().includes(currentSearch))
            .filter(a => !finished || itemState[getItemKey(cat, a.name)]?.packed);
        if (!visible.length) return;
        const section = document.createElement('div');
        section.className = 'packing-category-section';
        section.innerHTML = `<div class="packing-category-header">${escapeHtml(title)} <span style="font-size:0.6rem;font-weight:500;color:#7c5cff;text-transform:none;letter-spacing:0;">${tag}</span></div>`;
        visible.forEach(a => section.appendChild(buildItemRow(cat, a.name, false)));
        body.appendChild(section);
    };
    /* One section, last, after every required category: everything the
       model proposed is "just in case" as far as the user is concerned,
       and two AI headers in a row only read as clutter. */
    aiSection(AI_HINT_CATEGORY,
        [...hintAddedItems(aiHints), ...hintMaybeItems(aiHints)],
        tr('pack.ai.maybeTitle'), tr('pack.ai.label'));
    /* "Just in case" last, after every required category — it's the
       optional shelf, so it must never sit above something you actually
       need to pack. */


    // Custom-added items
    Object.entries(customItems).forEach(([cat, names]) => {
        if (!names.length) return;
        const section = document.createElement('div');
        section.className = 'packing-category-section';
        section.innerHTML = `<div class="packing-category-header">${escapeHtml(tCategory(cat))} <span style="font-size:0.6rem;font-weight:500;color:#5f9d30;text-transform:none;letter-spacing:0;">${tr('pack.customLabel')}</span></div>`;
        names.forEach(name => {
            if (currentSearch && !name.toLowerCase().includes(currentSearch)) return;
            const key    = getItemKey(cat, name);
            const packed = itemState[key]?.packed || false;
            if (finished && !packed) return;
            if (currentFilter === 'packed'     && !packed) return;
            if (currentFilter === 'not-packed' && packed)  return;
            section.appendChild(buildItemRow(cat, name, true));
        });
        if (section.children.length > 1) body.appendChild(section);
    });

    // "Show all / Fewer items" toggle (not relevant once packing is finished)
    if (!finished) {
        const toggle = document.createElement('button');
        toggle.style.cssText = 'margin:16px auto 4px;display:block;background:none;border:1px solid #cdd6de;border-radius:999px;padding:6px 18px;font-size:0.78rem;cursor:pointer;color:#4b5a66;font-family:inherit;';
        toggle.textContent = tr(showAllItems ? 'pack.showSuggestedOnly' : 'pack.browseAll');
        toggle.addEventListener('click', () => {
            showAllItems = !showAllItems;
            renderList();
        });
        body.appendChild(toggle);
    }
}

// ── Filters ──
document.querySelectorAll('.pl-filter, .packing-filter-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.pl-filter, .packing-filter-btn').forEach(b => {
            b.classList.remove('active', 'packing-filter-btn--active');
        });
        btn.classList.add('active', 'packing-filter-btn--active');
        currentFilter = btn.dataset.filter;
        renderList();
    });
});

// ── Search filter ──
const plSearch = document.getElementById('plSearch');
if (plSearch) {
    plSearch.addEventListener('input', () => renderList());
}

// ── Add item modal ──
const modal = document.getElementById('addItemModal');
document.getElementById('openAddItemModal').addEventListener('click', () => {
    modal.classList.add('is-visible');
    modal.setAttribute('aria-hidden', 'false');
});
document.getElementById('closeAddItemModal').addEventListener('click', closeModal);
document.getElementById('cancelAddItem').addEventListener('click', e => { e.preventDefault(); closeModal(); });

function closeModal() {
    modal.classList.remove('is-visible');
    modal.setAttribute('aria-hidden', 'true');
}

document.getElementById('addItemForm').addEventListener('submit', e => {
    e.preventDefault();
    const name     = document.getElementById('newItemName').value.trim();
    const category = document.getElementById('newItemCategory').value;
    const qty      = parseInt(document.getElementById('newItemQty').value) || 1;
    if (!name) return;

    // Check if it's already in ITEM_DB and just dismissed — un-dismiss instead
    const key    = getItemKey(category, name);
    const inDB   = ITEM_DB[category]?.some(i => i.name === name);
    if (inDB) {
        dismissed.delete(key);   // restore suggestion
    } else {
        if (!customItems[category]) customItems[category] = [];
        if (!customItems[category].includes(name)) customItems[category].push(name);
    }
    itemState[key] = { packed: false, qty };
    saveState();
    renderList();
    updateCounts();

    document.getElementById('newItemName').value = '';
    document.getElementById('newItemQty').value  = 1;
    closeModal();
});

// ── Init ──
let _collabChannel   = null;
let _collabTripId    = null;
let _syncInProgress  = false;
/* Set once initRealtimeCollab's channel subscribes (below) - _broadcastPackUpdate
   no-ops safely before that resolves, which covers the renderList()/
   updateCounts() calls right below running before the async channel setup
   has had a chance to finish. */
let _realtimeChannel = null;
let _realtimeUserId  = null;
renderList();
updateCounts();

// ══════════════════════════════════════════════════════
//  SHARE & COLLAB
// ══════════════════════════════════════════════════════

// Sharing this trip means adding the recipient as a real member of THIS
// SAME trip (via joinTrip.html's invite-code flow -> DB.joinTripByCode(),
// same trip_id, same packing_state.trip_id), which is what lets the
// realtime collab channel below (initRealtimeCollab) actually show both
// people's packing progress live. This used to instead build its own
// base64 snapshot of itemState and have the recipient "join" by creating
// a brand new, independently-owned trip seeded from that snapshot — that
// looked like sharing but wasn't: the recipient's trip had a different
// id, so nothing either person packed afterward ever reached the other
// (the "items ticked on one account never show up on the other" bug a
// reviewer caught). Using the same invite code every other part of the
// app already shares (tripPreview.html's "Copy Link"/"Share" buttons)
// fixes that by construction instead of re-solving it here.
function _buildShareUrl() {
    const code = tripData.inviteCode || tripData.id;
    return `${window.location.origin}/joinTrip.html?code=${encodeURIComponent(code)}`;
}

// Share modal
const shareModal    = document.getElementById('shareModal');
const shareUrlInput = document.getElementById('shareUrl');
const nativeShareBtn = document.getElementById('nativeShareBtn');
if (nativeShareBtn && navigator.share) {
    // Only show this button where the OS actually has a share sheet to
    // offer (AirDrop, Messages, WhatsApp, Telegram, Mail, etc.) — most
    // desktop browsers besides Safari have no navigator.share at all, so
    // "Copy Link" stays the only option there rather than showing a
    // button that would just silently do nothing.
    nativeShareBtn.style.display = 'flex';
    const orDivider = document.getElementById('shareOrDivider');
    if (orDivider) orDivider.style.display = 'block';
    nativeShareBtn.addEventListener('click', async () => {
        try {
            await navigator.share({
                title: tr('pack.share.nativeTitle', { destination: tripData.destination || tr('pack.share.defaultTrip') }),
                text:  tr('pack.share.nativeText',  { destination: tripData.destination || tr('pack.share.defaultThisTrip') }),
                url: shareUrlInput.value,
            });
        } catch {} // user cancelled — not an error
    });
}
document.getElementById('openShareModal').addEventListener('click', () => {
    const url = _buildShareUrl();
    shareUrlInput.value = url;
    document.getElementById('shareCopied').style.display = 'none';
    shareModal.classList.add('is-visible');
});
document.getElementById('closeShareModal').addEventListener('click', () => shareModal.classList.remove('is-visible'));
shareModal.addEventListener('click', e => { if (e.target === shareModal) shareModal.classList.remove('is-visible'); });

document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (modal.classList.contains('is-visible')) closeModal();
    if (shareModal.classList.contains('is-visible')) shareModal.classList.remove('is-visible');
});

document.getElementById('copyShareUrl').addEventListener('click', () => {
    navigator.clipboard.writeText(shareUrlInput.value).then(() => {
        const copied = document.getElementById('shareCopied');
        copied.style.display = 'block';
        setTimeout(() => { copied.style.display = 'none'; }, 2000);
    });
});

// BroadcastChannel for same-browser cross-tab live sync
(function initCollabSync() {
    const tid = tripData.id;
    if (!tid || typeof BroadcastChannel === 'undefined') return;
    _collabTripId  = tid;
    _collabChannel = new BroadcastChannel(`pm_pl_${tid}`);

    _collabChannel.onmessage = e => {
        const msg = e.data;
        if (!msg) return;

        if (msg.type === 'ping') {
            // Another tab just opened — show collab bar and ping back
            const bar = document.getElementById('collabBar');
            const lbl = document.getElementById('collabLabel');
            if (bar) bar.style.display = 'flex';
            if (lbl) lbl.textContent = tr('pack.collab.together');
            try { _collabChannel.postMessage({ type: 'pong' }); } catch(e) {}
        }

        if (msg.type === 'pong') {
            const bar = document.getElementById('collabBar');
            const lbl = document.getElementById('collabLabel');
            if (bar) bar.style.display = 'flex';
            if (lbl) lbl.textContent = tr('pack.collab.together');
        }

        if (msg.type === 'state') {
            let changed = false;
            (msg.items || []).forEach(([k, packed, qty]) => {
                const cur = itemState[k] || {};
                if (cur.packed !== !!packed) {
                    itemState[k] = { packed: !!packed, qty: qty || 1 };
                    changed = true;
                }
            });
            if (changed) {
                _syncInProgress = true;
                saveState(); renderList(); updateCounts();
                _syncInProgress = false;
            }
        }
    };

    // Announce presence to other tabs
    try { _collabChannel.postMessage({ type: 'ping' }); } catch(e) {}
})();

function _broadcastState() {
    if (!_collabChannel || _syncInProgress) return;
    const items = Object.entries(itemState).map(([k, v]) => [k, v.packed ? 1 : 0, v.qty || 1]);
    try { _collabChannel.postMessage({ type: 'state', items }); } catch(e) {}
}

// ── Supabase Realtime: live packing collaboration ACROSS devices/users ──
// BroadcastChannel above only ever worked between tabs of the same
// browser on the same device — not real collaboration between two
// different people. Combines postgres_changes (did someone just pack
// something) with Presence (is anyone else actually looking at this
// list right now) on one channel for this trip.
(async function initRealtimeCollab() {
    const tid = tripData.id;
    if (!tid || typeof window._pm_sbLoaded === 'undefined') return;
    const sbClient = await window._pm_sbLoaded;
    if (!sbClient) return;
    const { data: { session } } = await sbClient.auth.getSession();
    if (!session) return;
    const myUserId = session.user.id;

    const AVATAR_COLORS = ['#7cc63e','#4a90d9','#e67e22','#9b59b6','#e74c3c','#1abc9c','#f39c12'];
    const myName = Auth.getSession()?.name || 'You';

    /* Real trip members (not just whoever's online right now) - this is
       what makes collabBar a persistent "this trip is shared" indicator
       instead of only ever appearing the instant someone else happens to
       have the list open at the same moment. Fetched once; _renderPresence
       below falls back to this list whenever presence has nobody else
       currently active. */
    const allMembers = await DB.getTripMembers(tid);
    const otherMembers = allMembers.filter(m => m.user_id !== myUserId);

    /* The very first render (above, at module load) had no way to know
       yet whether this trip has other real members, so it used the
       solo-trip default (listGender = userGender). Now that's known -
       widen the list and re-render if it turns out this IS actually
       shared, so two people never see different item counts for "the
       same list". A solo trip leaves listGender alone. */
    const isShared = otherMembers.length > 0;
    const resolved = isShared ? _sharedGenderFor(allMembers) : userGender;
    _cacheListGender(isShared ? resolved : null);
    if (listGender !== resolved) {
        listGender = resolved;
        renderList();
        updateCounts();
    }

    function _renderCollabBar(people, { live }) {
        const bar = document.getElementById('collabBar');
        const lbl = document.getElementById('collabLabel');
        const avatarsEl = document.getElementById('collabAvatars');
        if (!people.length) { if (bar) bar.style.display = 'none'; return; }
        if (bar) { bar.style.display = 'flex'; bar.classList.toggle('pl-collab-bar--live', live); }
        if (lbl) lbl.textContent = live
            ? (people.length === 1
                ? tr('pack.collab.oneHere', { name: people[0].name })
                : tr('pack.collab.manyHere', { count: people.length }))
            : tr('pack.collab.sharedWith', { names: people.map(p => p.name || tr('tripPreview.aPackmate')).join(', ') });
        if (avatarsEl) {
            avatarsEl.innerHTML = people.slice(0, 4).map((p, i) =>
                `<span style="background:${AVATAR_COLORS[i % AVATAR_COLORS.length]}" title="${escapeHtml(p.name || '')}">${escapeHtml((p.name || '?').trim().charAt(0).toUpperCase())}</span>`
            ).join('');
        }
    }
    _renderCollabBar(otherMembers, { live: false });

    // Presence: who's ACTUALLY here right now, not just "made a change
    // recently" — the two are complementary. Presence answers "is anyone
    // else looking at this list at this moment"; postgres_changes below
    // answers "did someone just pack something". No one currently present
    // falls back to the persistent otherMembers state above rather than
    // hiding the bar outright — the trip is still shared either way.
    function _renderPresence(channel) {
        const state = channel.presenceState();
        const others = Object.values(state).flat().filter(p => p.user_id !== myUserId);
        _renderCollabBar(others.length ? others : otherMembers, { live: !!others.length });
    }

    /* Merges a remote item_state map into ours - shared by both the
       postgres_changes and broadcast listeners below, which exist for
       two different reasons: postgres_changes fires on packing_state's
       actual row writes, but that table's RLS (migrations 0004/0006/
       0009) only ever grants a SELECT on auth.uid() = user_id, and
       Realtime enforces that same RLS for postgres_changes delivery -
       so in practice this trip-mate was never receiving the other
       person's row changes at all, even though both were correctly
       members of the same trip_id. Broadcast messages aren't gated by
       any table's RLS (they're just messages sent to whoever's
       subscribed to this channel, not a row read), so it's the one
       that's actually guaranteed to reach the other person - kept
       postgres_changes alongside it as a harmless no-op fallback in
       case a future project setting changes that. */
    function _mergeRemoteItemState(remoteItemState) {
        let changed = false;
        Object.entries(remoteItemState || {}).forEach(([k, v]) => {
            const cur = itemState[k] || {};
            if (cur.packed !== !!v.packed) {
                itemState[k] = { packed: !!v.packed, qty: v.qty || cur.qty || 1 };
                changed = true;
            }
        });
        if (changed) {
            _syncInProgress = true;
            saveState(); renderList(); updateCounts();
            _syncInProgress = false;
        }
    }

    const channel = sbClient.channel(`packing-state-${tid}`, { config: { presence: { key: myUserId } } })
        .on('postgres_changes', {
            event: '*', schema: 'public', table: 'packing_state',
            filter: `trip_id=eq.${tid}`,
        }, payload => {
            const row = payload.new;
            if (!row || row.user_id === myUserId) return; // ignore our own write echoing back
            _mergeRemoteItemState(row.item_state);
        })
        .on('broadcast', { event: 'pack_update' }, ({ payload }) => {
            if (!payload || payload.userId === myUserId) return; // ignore our own write echoing back
            _mergeRemoteItemState(payload.itemState);
        })
        .on('presence', { event: 'sync' },  () => _renderPresence(channel))
        .on('presence', { event: 'join' },  () => _renderPresence(channel))
        .on('presence', { event: 'leave' }, () => _renderPresence(channel))
        .subscribe(async status => {
            if (status === 'SUBSCRIBED') {
                await channel.track({ user_id: myUserId, name: myName });
                _realtimeChannel = channel;
                _realtimeUserId  = myUserId;
            }
        });
})();

/* Called from updateCounts() alongside the same-device _broadcastState()
   whenever itemState changes - see _mergeRemoteItemState's comment above
   for why this (not postgres_changes) is what's actually relied on to
   reach another trip member live. */
function _broadcastPackUpdate() {
    if (!_realtimeChannel || !_realtimeUserId || _syncInProgress) return;
    _realtimeChannel.send({
        type: 'broadcast',
        event: 'pack_update',
        payload: { userId: _realtimeUserId, itemState },
    });
}

/* Pulls fresh own-row pack state, then merges in what trip-mates already
   packed (get_trip_packing_states — see its comment below for why that's
   a separate RPC, not a plain packing_state query), and re-renders in
   place. Used both for the one-time on-load sync right below AND by
   collabRefreshBtn's manual "update collaborative list" handler further
   down — same logic either way, just whether it's automatic-once or
   on-demand. Never a location.reload(): on a cold app launch the own-row
   pull almost always fires (local cache is stale/empty vs. Supabase), so
   reloading here read as the packing page "reloading twice" right after
   opening the app for what's really just a data refresh. */
async function _syncSharedPackState() {
    if (!tripData.id) return;

    const before = localStorage.getItem(`pm_pack_${tripData.id}`);
    const ownChanged = await DB.syncPackState(tripData.id);
    if (ownChanged && localStorage.getItem(`pm_pack_${tripData.id}`) !== before) {
        const fresh = JSON.parse(localStorage.getItem(`pm_pack_${tripData.id}`) || '{}');
        itemState   = fresh.itemState   || {};
        dismissed   = new Set(fresh.dismissed || []);
        customItems = fresh.customItems || {};
    }

    /* packing_state's own RLS (migrations 0004/0006/0009) grants nothing
       beyond our own row — this is what catches us up on items trip-mates
       packed while we were offline, which initRealtimeCollab() above only
       ever delivers live if both people happen to be online at the same
       moment. Same merge rule as that live handler: adopt a trip-mate's
       packed/qty for a key whenever it differs from ours, never touching
       dismissed/customItems (personal list curation, not shared state). */
    const myUserId = Auth.getSession()?.userId;
    if (myUserId) {
        const rows = await DB.getTripPackingStates(tripData.id);
        rows.forEach(row => {
            if (row.user_id === myUserId) return;
            Object.entries(row.item_state || {}).forEach(([k, v]) => {
                const cur = itemState[k] || {};
                if (cur.packed !== !!v.packed) {
                    itemState[k] = { packed: !!v.packed, qty: v.qty || cur.qty || 1 };
                }
            });
        });
    }

    _syncInProgress = true;
    saveState(); renderList(); updateCounts();
    _syncInProgress = false;
}

if (tripData.id && !sessionStorage.getItem('pm_pl_synced')) {
    sessionStorage.setItem('pm_pl_synced', '1');
    _syncSharedPackState().catch(() => {});
}

/* Manual "update collaborative list" escape hatch — only shown at all
   when collabBar itself is (i.e. there's genuinely someone else on this
   trip), since there's nothing to sync otherwise. Live broadcast updates
   and the on-load sync above already keep this automatic; this just
   re-runs the exact same _syncSharedPackState() on demand, in place, with
   no page reload, for whenever someone wants to be sure right now. */
document.getElementById('collabRefreshBtn')?.addEventListener('click', async e => {
    const btn = e.currentTarget;
    if (btn.classList.contains('pl-collab-refresh--spinning')) return;
    btn.classList.add('pl-collab-refresh--spinning');
    try { await _syncSharedPackState(); } catch (err) {}
    setTimeout(() => btn.classList.remove('pl-collab-refresh--spinning'), 700);
});

/* ═══════════════════════════════════════════════════════════════
   AI PACKING HINTS

   The engine sets quantities from trip length and headcount alone, which
   is all it can know - not the climate, not whether there's laundry, not
   that a business trip needs a fresh shirt a day. /api/packing-hints asks
   a model to adjust the ones that are actually wrong and to name a few
   things this specific destination needs that a generic catalogue can't
   contain (socket type, dress codes, cash customs).

   Stored once per trip in trip_packing_hints and read by every member, so
   two people on a shared trip can never see different quantities - the
   failure mode behind the reported "107 items vs 124". Generation goes
   through the endpoint; reading is a plain RLS-guarded SELECT, so opening
   a list costs nothing.

   Everything here degrades to silence. No hints, a failed request, an
   expired session or no network all leave the deterministic list exactly
   as it was, and only an explicit button press ever surfaces an error.
   ═══════════════════════════════════════════════════════════════ */

/* No button: the list should simply arrive refined. newTrip.html kicks a
   refinement off the moment a trip is saved, so by the time anyone opens
   the packing list the row is usually already there. loadAiHints() below
   then just reads it.

   Opening a list with no hints (a trip created before this existed) or
   with hints generated from inputs the user has since edited triggers one
   silent refinement here. Silent is the point - the user didn't ask for
   it, so a failure must cost them nothing and say nothing. The server's
   10/hr per-user rate limit is what stops this becoming chatty. */
let _aiRefineTried = false;

async function refineWithAi({ silent = true } = {}) {
    if (!tripData.id || _aiRefineTried) return;
    _aiRefineTried = true;

    // Without an abort this can hang on a dead connection forever; the
    // brief fetch in tripPreview.html learned the same lesson.
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 20000);
    try {
        const token = await Auth.getTokenAsync();
        if (!token) return;
        const res = await fetch('/api/packing-hints', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
            body: JSON.stringify({
                tripId: tripData.id,
                destination: tripData.destination || '',
                country: tripData.destinationCountry || '',
                fromDate: tripData.fromDate || '',
                toDate: tripData.toDate || '',
                travelers: tripData.travelers || 1,
                activityCategories: tripData.activityCategories || [],
                weatherTags: tripData.weatherTags || [],
                travelMode: tripData.travelMode || '',
            }),
            signal: ctrl.signal,
        });
        if (!res.ok) return;
        const body = await res.json().catch(() => ({}));
        if (!body.payload) return;
        aiHints = body.payload;
        aiHintsStale = false;
        renderList();
        updateCounts();
    } catch (e) {
        /* silent by design - the deterministic list is already correct */
    } finally {
        clearTimeout(timer);
    }
}

async function loadAiHints() {
    if (!tripData.id) return;
    try {
        // Same client handle initRealtimeCollab() uses — `_pm_sbLoaded` is the
        // promise auth.js resolves once the Supabase SDK is up.
        if (typeof window._pm_sbLoaded === 'undefined') return;
        const client = await window._pm_sbLoaded;
        if (!client) return;
        const { data, error } = await client
            .from('trip_packing_hints')
            .select('payload,inputs_hash')
            .eq('trip_id', tripData.id)
            .maybeSingle();
        if (!error && data) {
            aiHints = data.payload || null;
            // Hints are keyed to the trip they were generated from. If the
            // dates, destination, headcount or activities changed since,
            // they describe a different trip - keep showing them (stale
            // numbers beat none) and quietly regenerate below.
            /* Stale for either reason: the trip changed since these were
               generated, OR the payload predates the current shape (see
               HINTS_PAYLOAD_VERSION). The second case is why a trip that
               already had hints never grew a Just in case section — its
               inputs_hash still matched perfectly. */
            aiHintsStale = (!!data.inputs_hash && data.inputs_hash !== hintsInputsHash(tripData))
                || hintsPayloadOutdated(aiHints);
            renderList();
            updateCounts();
        }
        if (!aiHints || aiHintsStale) refineWithAi();
    } catch (e) {
        /* silent by design - the list is already correct without hints */
    }
}

loadAiHints();
