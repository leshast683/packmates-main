// ═══════════════════════════════════════════════════════════════
//  TRAVELER COVER PHOTOS — single source of truth.
//
//  The banner behind a Community Traveler's profile. These are preset,
//  bundled photos: they used to be live Pexels fetches keyed off each
//  traveler's `coverDest`, which meant a network round-trip per traveler
//  per page view, a gradient placeholder until it landed, and a different
//  photo for the same person depending on what Pexels returned that day.
//
//  Loaded by discover.html and profile.html (both render a traveler
//  profile modal). Ported to Swift in TravelerCovers.swift — keep the two
//  in step; the count and the index function must agree or the same
//  traveler gets a different banner on web than in the app.
// ═══════════════════════════════════════════════════════════════

/* Bumped by scripts/add-traveler-covers.js when photos are added. Files
   are img/traveler-covers/traveler_cover_1.jpg .. _<COUNT>.jpg, and the
   native app bundles the same images as traveler_cover_<N> imagesets. */
const TRAVELER_COVER_COUNT = 24;

const TRAVELER_COVER_PHOTOS = Array.from(
    { length: TRAVELER_COVER_COUNT },
    (_, i) => `img/traveler-covers/traveler_cover_${i + 1}.jpg`
);

/* Which photo a given traveler gets.

   Keyed off the traveler's identity, NOT their position in the list. The
   old `idx % length` looked equivalent but wasn't: real (non-demo)
   travelers are fetched and spliced into the array, so a real user's
   index — and therefore their banner — changed depending on how many
   other people happened to be discoverable that day. Hashing a stable key
   means a traveler keeps the same banner forever, and the native app can
   reproduce the exact same choice without sharing an array order.

   djb2, the same small hash lib/packing-items.js uses: it only has to
   spread 13-odd buckets evenly, not resist collisions. */
function travelerCoverIndex(key, count) {
    const n = count || TRAVELER_COVER_COUNT;
    const s = String(key == null ? '' : key);
    let h = 5381;
    for (let i = 0; i < s.length; i++) h = ((h * 33) ^ s.charCodeAt(i)) >>> 0;
    return n > 0 ? h % n : 0;
}

/* `key` is _followKey(t) — a real user's own id, or the demo avatar code
   for a fabricated traveler. Both pages already compute exactly that for
   follow state, so there's no new identity concept here. */
function travelerCoverPhoto(key) {
    return TRAVELER_COVER_PHOTOS[travelerCoverIndex(key)];
}

/* Node export (inert in a browser) so scripts/add-traveler-covers.js can
   read the current count without re-parsing the file by hand. */
if (typeof module !== 'undefined' && module.exports) {
    module.exports = {
        TRAVELER_COVER_COUNT, TRAVELER_COVER_PHOTOS,
        travelerCoverIndex, travelerCoverPhoto,
    };
}
