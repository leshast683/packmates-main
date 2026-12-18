/**
 * /api/packing-hints — secured AI endpoint
 * Guards: CORS origin check · JWT auth · trip-membership check · per-user
 *         rate limit · input sanitisation · output validation
 *
 * Adjusts packing quantities and proposes a few destination-specific items
 * the fixed catalogue can't know about. The deterministic engine in
 * lib/packing-items.js stays the source of truth: this only ever refines
 * what that engine already produced, and a failure here leaves the list
 * exactly as it was.
 *
 * Generation only. Clients READ the stored hints straight from
 * trip_packing_hints via RLS (members may SELECT), so opening a packing list
 * costs no function invocation and no model call.
 */
const { checkRateLimit } = require('./_rate-limit');
const { validateHints, strip, MAX_ADDED, MIN_MAYBE, MAX_MAYBE, MAX_QTY } = require('./_packing-hints-validate');
const {
  buildTripProfile, getSuggestedItemKeys, defaultQtyFor,
  hintsInputsHash, tripDays, ITEM_DB, HINTS_PAYLOAD_VERSION,
} = require('../lib/packing-items.js');
/* Same list the validator enforces — only icons BOTH clients can draw.
   Offering the model anything else would just produce items that get
   dropped, or worse, render on web and vanish in the app. */
const ICON_KEY_LIST = require('../lib/icon-asset-keys.json');

const ALLOWED_ORIGINS = ['https://packmatesai.com', 'https://www.packmatesai.com'];
const MAX_CALLS_PER_HOUR = 10;
const MAX_DEST_LEN = 120;
const MAX_CTRY_LEN = 80;

/* Item lookup by "Cat::Name", built once per cold start. */
const ITEM_BY_KEY = new Map();
for (const [cat, items] of Object.entries(ITEM_DB)) {
  for (const item of items) ITEM_BY_KEY.set(`${cat}::${item.name}`, { cat, item });
}
const ICON_KEYS = ICON_KEY_LIST.join(', ');

module.exports = async function handler(req, res) {
  /* ── CORS ────────────────────────────────────────────────────────── */
  const origin = req.headers.origin || '';
  if (ALLOWED_ORIGINS.includes(origin)) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
  }
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ error: 'Method not allowed.' });

  /* ── Payload size guard ──────────────────────────────────────────── */
  /* The body is trip inputs only — the item list is computed here, not sent,
     so this stays small even for a 26-activity trip. */
  const rawBody = JSON.stringify(req.body || '');
  if (rawBody.length > 4096) return res.status(413).json({ error: 'Request too large.' });

  const SB_URL = process.env.SUPABASE_URL;
  const SB_KEY = process.env.SUPABASE_ANON_KEY;
  const SERVICE_KEY = process.env.SUPABASE_SERVICE_KEY;
  if (!SB_URL || !SB_KEY || !SERVICE_KEY) {
    return res.status(500).json({ error: 'Server configuration error.' });
  }

  /* ── Auth: verify Supabase JWT ───────────────────────────────────── */
  const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, '').trim();
  if (!token) return res.status(401).json({ error: 'Authentication required.' });

  let userId;
  try {
    const userRes = await fetch(`${SB_URL}/auth/v1/user`, {
      headers: { apikey: SB_KEY, Authorization: `Bearer ${token}` },
    });
    if (!userRes.ok) return res.status(401).json({ error: 'Invalid or expired session. Please log in again.' });
    const userData = await userRes.json();
    userId = userData?.id;
    if (!userId) return res.status(401).json({ error: 'Invalid session.' });
  } catch {
    return res.status(401).json({ error: 'Could not verify session.' });
  }

  /* ── Input validation ────────────────────────────────────────────── */
  const body = req.body || {};
  const tripId = strip(body.tripId, 64);
  const destination = strip(body.destination, MAX_DEST_LEN);
  const country = strip(body.country, MAX_CTRY_LEN);
  if (!tripId) return res.status(400).json({ error: 'Missing tripId.' });
  if (!destination) return res.status(400).json({ error: 'Missing destination.' });

  /* ── Membership ──────────────────────────────────────────────────────
     Called with the CALLER'S token, not the service key: is_trip_member()
     reads auth.uid(), so a service-role call would evaluate as "no user" and
     the check would be meaningless. Without this, any authenticated user
     could spend another user's quota and overwrite their trip's hints. */
  try {
    const memberRes = await fetch(`${SB_URL}/rest/v1/rpc/is_trip_member`, {
      method: 'POST',
      headers: { apikey: SB_KEY, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_trip_id: tripId }),
    });
    if (!memberRes.ok) return res.status(403).json({ error: 'Not your trip.' });
    if ((await memberRes.json()) !== true) return res.status(403).json({ error: 'Not your trip.' });
  } catch {
    return res.status(403).json({ error: 'Could not verify trip access.' });
  }

  /* ── Rate limiting ───────────────────────────────────────────────── */
  const rl = await checkRateLimit({
    userId, endpoint: 'packing-hints', maxPerHour: MAX_CALLS_PER_HOUR, SB_URL, SERVICE_KEY,
  });
  if (!rl.allowed) {
    return res.status(429).json({
      error: `Rate limit reached (${MAX_CALLS_PER_HOUR}/hr). Try again in ${rl.resetIn} minute${rl.resetIn !== 1 ? 's' : ''}.`,
    });
  }
  const rateLimitWrite = rl.writePromise;

  /* ── The base list, computed here ────────────────────────────────────
     Deliberately NOT taken from the request. The same lib/packing-items.js
     both clients run is required above, so the server and the two clients
     cannot disagree about what was suggested — and a client can't widen the
     set of keys the model is allowed to touch by lying about it. */
  const tripData = {
    destination,
    destinationCountry: country || null,
    fromDate: /^\d{4}-\d{2}-\d{2}$/.test(body.fromDate || '') ? body.fromDate : null,
    toDate: /^\d{4}-\d{2}-\d{2}$/.test(body.toDate || '') ? body.toDate : null,
    travelers: Math.max(1, Math.min(100, parseInt(body.travelers) || 1)),
    activityCategories: Array.isArray(body.activityCategories)
      ? body.activityCategories.slice(0, 26).map(a => strip(a, 40)).filter(Boolean) : [],
    weatherTags: Array.isArray(body.weatherTags)
      ? body.weatherTags.slice(0, 10).map(t => strip(t, 20)).filter(Boolean) : [],
    /* "flying" | "car" | "train" | "" — anything else is ignored rather
       than echoed into the prompt. */
    travelMode: ['flying', 'car', 'train'].includes(strip(body.travelMode, 10)) ? strip(body.travelMode, 10) : '',
  };

  const profile = buildTripProfile(tripData);
  const suggestedKeys = getSuggestedItemKeys({
    profile, userGender: 'nonbinary', dismissed: new Set(), customItems: {},
  });

  /* Only items whose quantity could sensibly move are worth asking about —
     shared gear is always 1 and one-per-traveller items rarely need tuning,
     so sending all ~85 just spends tokens on rows the model should leave
     alone. `per` items are the whole point of the exercise. */
  const adjustable = suggestedKeys
    .map(k => ({ key: k, ...(ITEM_BY_KEY.get(k) || {}) }))
    .filter(e => e.item && !e.item.shared && e.item.per)
    .map(e => `${e.key} (now ${defaultQtyFor(e.item, tripData)})`);

  /* Every item already on the list, by name. The model used to see only
     the ~11 quantity-adjustable ones, so it had no idea the other ~91
     existed and happily proposed things that were already there under a
     different name — "Thermal Base Layer" next to the Thermal Underwear
     it couldn't see. Names only, comma-separated: cheap, and it's the
     only way the model can avoid duplicating the list. */
  const alreadyOnList = [...new Set(
    suggestedKeys.map(k => k.split('::')[1]).filter(Boolean)
  )].join(', ');

  const days = tripDays(tripData);
  const activities = tripData.activityCategories.join(', ') || 'none specified';
  const weather = tripData.weatherTags.join(', ') || 'unknown';

  const prompt = `You are refining a packing list that was generated by a deterministic rules engine. Return ONLY valid JSON, no markdown, no explanation.

TRIP
Destination: ${destination}${country ? `, ${country}` : ''}
Dates: ${tripData.fromDate || 'unspecified'} to ${tripData.toDate || 'unspecified'} (${days} day${days === 1 ? '' : 's'})
Travellers: ${tripData.travelers}
Activities: ${activities}
Travelling by: ${tripData.travelMode || 'unspecified'}
Forecast tags: ${weather}${tripData.weatherTags.includes('freeze') ? ' — "freeze" means the forecast low for this trip is below 0°C' : ''}

ALREADY ON THE LIST — never propose any of these in "added" or "maybe", and never a synonym or restatement of one (a "Thermal Base Layer" is Thermal Underwear; a "Rain Shell" is a Rain Jacket):
${alreadyOnList}

The engine sets quantities from trip length and headcount alone. It knows nothing about climate, humidity, laundry access, or dress codes. Adjust ONLY the quantities that are genuinely wrong, and only for these items:
${adjustable.join('\n')}

Rules:
- Leave an item out entirely if its current quantity is already reasonable. Changing nothing is a valid answer.
- Quantities are for all ${tripData.travelers} travellers combined.
- "why" must be under 80 characters, specific to this trip, and must not restate the number.
- "added" is for things the catalogue cannot contain: plug/socket type, cultural dress requirements, cash customs, altitude, specific local hazards. Prefer FEWER - zero, one or two is the normal answer, ${MAX_ADDED} is the hard maximum. An empty array is a good answer and is better than padding with anything merely plausible or generic. Only include an item a well-travelled friend would actually think to mention about THIS destination.
- "maybe" is the "Just in case" shelf: optional nice-to-haves, not things the trip requires. NOTHING has a reserved place on it. Every single item must be there because of THIS trip's destination, forecast or activities, and its "why" must name that reason. If you cannot say which of those three put an item on the shelf, it does not belong on the shelf.
  Most of the shelf should come from this pool — items the catalogue has artwork for but never suggests on its own. Take the ones the trip earns and leave the rest:
      • Sub-zero forecast only ("freeze" tag, low below 0°C): "Hand Warmers" (hand_warmers), "Thermal Socks" (thermal_socks). Thermal Socks are wanted even if Wool Socks is already on the required list — a deliberately warmer spare, the one exception to the no-repeats rule.
      • Cold or chilly forecast: "Fleece Vest" (fleece_vest), "Fleece Sweater" (fleece_sweater), "Vest" (vest).
      • Sub-zero forecast ONLY (the "freeze" tag, i.e. the low is below 0°C — −1°C counts): ALWAYS include at least one of "Cold Medicine" (cold_medicine) or "Throat Lozenges" (throat_lozenges), and preferably both. Getting ill is the thing that actually ruins a cold trip and neither is easy to buy abroad. Never put either of them on a trip without that tag — not for a merely chilly or wet forecast, and not for a long trip.
      • Anything but a hot forecast, for someone who wants the option of looking good: "Leather Jacket" (leather_jacket), "Denim Jacket" (denim_jacket), "Bomber Jacket" (bomber_jacket).
      • Hot or beach trips: "Espadrilles" (espadrilles), "Linen Trousers" (linen_trousers) — smart enough for dinner, cool enough for the heat. Also good on a Cruise.
      • Dining, Night Out or Cruise: "Casual Evening Outfit" (evening_outfit) and "Breath Spray" (breath_spray) — both also fit a Business trip. Take the Breath Spray whenever one of those is on the trip; it is small, it is the kind of thing nobody remembers, and a shelf for an evening-out trip without it is incomplete. Also "Chinos" (chinos), which suits Business and City Sightseeing too.
      • Something worth photographing — City Sightseeing, Hiking, Beach, Cruise, Road Trip, Camping: "Tripod" (tripod). For the open-scenery half of that list — Hiking, Beach, Cruise, Road Trip, Skiing, Camping — "Drone" (drone).
      • Hiking or Camping: "Compass" (compass), "Headlamp" (headlamp), "Binoculars" (binoculars) — also good on a Cruise. "Gaiters" (gaiters) only when the forecast is also wet or snowy.
      • Hiking or Gym: "Trail Runners" (trail_runners), "Smart Watch" (smart_watch) — also for Skiing.
      • Beach or Swimming: "Beach Mat" (beach_mat).
      • Anywhere kit meets water — Beach, Swimming, a Cruise, a wet Hike or Camping, or a rainy forecast: "Dry Bag" (dry_bag).
      • Hot, Beach or Skiing: "Sunburn Relief Spray" (sunburn_relief).
      • Long hours sitting together — travelling by train, a Road Trip or a Cruise: "Travel Games" (travel_games), "Reusable Utensils" (reusable_utensils) — also for Camping.
      • A cold forecast, a long sit (train, Road Trip, Cruise), Camping, Hiking or Skiing: "Travel Mug" (travel_mug).
      • City Sightseeing, Theme Park, Beach or Hiking: "Day Bag" (day_bag).
      • Business: "USB Drive" (usb_drive). "Mini Sewing Kit" (sewing_kit) for Business or any trip over 5 days.
      • Trips longer than 8 days: "Laundry Bag" (laundry_bag).
      • Trips over 5 days, or any trip with repeated repacking (Road Trip, Cruise, by train): "Packing Cubes" (packing_cubes).
      • Somewhere a printed booking still helps — a remote lodge, a cabin, a hostel, anywhere patchy signal makes an online check-in unreliable: "Lodge Confirmation" (lodge_confirmation).
      • Anything but a hot forecast, or any Business trip: "Cardigan" (cardigan).
      • A high-altitude destination (Cusco, La Paz, Lhasa, the Andes or Himalaya, a mountain trek or a ski resort well above 2500m) where the trip also involves Hiking, Camping or Skiing: "Altitude Sickness Tablets" (altitude_tablets). Judge the altitude from the destination yourself — the trip data does not carry it. Skip this entirely for a city at sea level.
      • Cold, sub-zero, snowy, skiing, hiking or camping, or any flight: "Hand Cream" (hand_cream). Cold air, cabin air and wind all crack hands, and it is a cheap fix nobody packs unprompted. Take it on any such trip rather than saving it for a winter one.
      • Any trip, if it genuinely helps: "Pain Relievers" (pain_relievers), "Ziplock Bags" (ziplock_bags), "Printed Boarding Pass" (boarding_pass), "Antibacterial Wipes" (antibacterial_wipes), "Travel Tissues" (travel_tissues), "Travel Insurance Documents" (travel_insurance), "Face Mask" (face_mask) — especially on a long, international, adventurous or winter-sports trip. A Face Mask suits a flight, a long train journey or a crowded city in particular.
  Use the EXACT names and icons above when you take one of those. An item whose condition this trip does not meet will be rejected, so do not reach for it.
  Then invent whatever else THIS trip makes sense of, and lean on this to reach the target length. You are not limited to the pool. Match the item to the trip, not to a generic travel checklist: a dry bag for a boat day, a door wedge for a hostel, a power strip for a shared room, blister plasters for a walking city, a modest scarf for temple visits, a plug adapter for a sailing charter. Each still needs an "icon" from the list below, so pick the closest one that reads correctly.
  Aim for AT LEAST ${MIN_MAYBE} items and never more than ${MAX_MAYBE}. If this trip does not earn ${MIN_MAYBE} from the pool, invent the rest rather than taking a pool item whose condition is not met.
  Never repeat anything from "added" or anything already on the list above, and never two items that are the same thing under different names. A shelf shorter than ${MIN_MAYBE} means you stopped thinking about the trip too early; padding it with things nobody would ever pack is just as wrong.
- Each item in "added" and "maybe" MUST pick "icon" from exactly this list: ${ICON_KEYS}
- Quantities must be integers from 1 to ${MAX_QTY}.

{
  "qty": { "Category::Item": { "qty": 8, "why": "short reason" } },
  "added": [ { "name": "Short Name", "icon": "icon_key", "qty": 1, "shared": true, "why": "short reason" } ],
  "maybe": [ { "name": "Leather Jacket", "icon": "leather_jacket", "qty": 1, "why": "short reason" } ]
}`;

  /* ── Claude call ─────────────────────────────────────────────────── */
  const apiKey = process.env.ANTHROPIC_API_KEY;
  if (!apiKey) {
    await rateLimitWrite.catch(() => {});
    return res.status(500).json({ error: 'AI service not configured.' });
  }

  let validated;
  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        model: 'claude-haiku-4-5-20251001',
        max_tokens: 1536,
        messages: [{ role: 'user', content: prompt }],
      }),
    });

    await rateLimitWrite.catch(() => {});

    const data = await r.json();
    const text = data?.content?.[0]?.text || '';
    const match = text.match(/\{[\s\S]*\}/);
    if (!match) return res.status(502).json({ error: 'Bad AI response.' });

    let parsed;
    try { parsed = JSON.parse(match[0]); }
    catch { return res.status(502).json({ error: 'AI returned a malformed response.' }); }

    /* The trip facts the shelf's conditions are judged against. Without
       this the "only when the forecast is sub-zero" style rules are advice
       the model is free to ignore — which is how hand warmers reached a
       mild Barcelona trip. */
    /* Every flag CONDITIONAL_SHELF_ITEMS reads. Keep the two in step: a
       missing flag is undefined, which is falsy, so the item it gates
       would be silently rejected on every trip rather than erroring. */
    const shelfContext = {
      freezing: !!profile.freezing,
      cold: !!profile.cold,
      hot: !!profile.hot,
      rainy: !!profile.rainy,
      snowy: !!profile.snowy,
      beach: !!profile.beach,
      swimming: !!profile.swimming,
      hiking: !!profile.hiking,
      camping: !!profile.camping,
      ski: !!profile.ski,
      gym: !!profile.gym,
      business: !!profile.business,
      dining: !!profile.dining,
      nightOut: !!profile.nightOut,
      cruise: !!profile.cruise,
      themePark: !!profile.themePark,
      roadTrip: !!profile.roadTrip,
      citySightseeing: !!profile.citySightseeing,
      train: tripData.travelMode === 'train',
      days,
    };
    validated = validateHints(parsed, suggestedKeys, shelfContext);
  } catch {
    await rateLimitWrite.catch(() => {});
    return res.status(503).json({ error: 'AI service temporarily unavailable.' });
  }

  /* ── Persist ─────────────────────────────────────────────────────────
     Service key: trip_packing_hints has RLS on and no write policy at all,
     so this is the only path that can write it. One row per trip, so every
     member reads identical hints — two members of a shared trip can never
     see different quantities, which is the failure this storage model
     exists to prevent. */
  const payload = {
    v: HINTS_PAYLOAD_VERSION, qty: validated.qty, added: validated.added, maybe: validated.maybe,
    generatedAt: new Date().toISOString(),
  };
  const inputsHash = hintsInputsHash(tripData);

  try {
    await fetch(`${SB_URL}/rest/v1/trip_packing_hints?on_conflict=trip_id`, {
      method: 'POST',
      headers: {
        apikey: SERVICE_KEY,
        Authorization: `Bearer ${SERVICE_KEY}`,
        'Content-Type': 'application/json',
        Prefer: 'resolution=merge-duplicates,return=minimal',
      },
      body: JSON.stringify({
        trip_id: tripId,
        payload,
        inputs_hash: inputsHash,
        created_by: userId,
        updated_at: new Date().toISOString(),
      }),
    });
  } catch {
    /* The hints are still worth returning to the caller that just paid for
       them; they simply won't be shared with other members or survive a
       reload. Not worth failing the request over. */
  }

  return res.json({ payload, inputsHash, dropped: validated.dropped.length });
};
