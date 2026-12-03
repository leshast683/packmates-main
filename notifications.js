/**
 * Packmates AI notification engine.
 * Handles: smart trip-aware pushes, top-of-page toast, bell badge.
 * Include after auth.js on every authenticated page.
 */
(function () {
  'use strict';

  // ── Storage ──────────────────────────────────────────────────────
  function _key() {
    try {
      const email = (typeof Auth !== 'undefined' && Auth.getSession?.()?.email)
        || JSON.parse(localStorage.getItem('pm_session') || 'null')?.email;
      return email ? `pm_notifications_${email}` : null;
    } catch { return null; }
  }
  function _load() {
    const k = _key();
    if (!k) return [];
    try { return JSON.parse(localStorage.getItem(k) || '[]'); } catch { return []; }
  }
  function _save(list) {
    const k = _key();
    if (k) localStorage.setItem(k, JSON.stringify(list));
  }

  // ── Settings (Profile > Notifications toggles) ────────────────────
  function _notifSettings() {
    try { return JSON.parse(localStorage.getItem('pm_profile') || '{}').notif || {}; } catch { return {}; }
  }

  // ── Push (returns true if genuinely new) ─────────────────────────
  // Respects the "Push Notifications" master toggle in Profile >
  // Notifications (Settings > Notifications > Push Notifications,
  // "In-app alerts") - same default (off) as that toggle's own UI.
  function push(type, text, tripName, dedupId) {
    if (_notifSettings().push === false) return false; // undefined/true = on (default)
    const list = _load();
    if (dedupId && list.some(n => n.dedupId === dedupId)) return false;
    list.unshift({
      id:       Date.now() + Math.floor(Math.random() * 999),
      dedupId:  dedupId || null,
      type, text, tripName,
      time:     new Date().toISOString(),
      read:     false,
    });
    _save(list);
    return true;
  }

  // ── Unread count ─────────────────────────────────────────────────
  function unreadCount() { return _load().filter(n => !n.read).length; }

  // ── Bell badge — intentionally no-op (badge removed per design) ──
  function updateBell() {}

  // ── Toast ────────────────────────────────────────────────────────
  let _toastTimer = null;

  function _injectStyles() {
    if (document.getElementById('pm-notify-css')) return;
    const el = document.createElement('style');
    el.id = 'pm-notify-css';
    el.textContent = `
      /* ── Toast ──
         Card anatomy modeled on the app's notification-card mockup: a
         pastel-tinted 3D-style icon square, bold title + lighter subtitle,
         a small time stamp in the top-right corner, and a large faint
         "travel stamp" echo of the icon bottom-right for texture. */
      .pm-toast {
        position: fixed;
        top: -140px;
        left: 50%;
        transform: translateX(-50%);
        z-index: 99998;
        background: rgba(255,255,255,0.92);
        border: 1px solid rgba(255,255,255,0.6);
        border-radius: 20px;
        padding: 14px 16px;
        display: flex;
        align-items: flex-start;
        gap: 12px;
        width: min(calc(100vw - 32px), 400px);
        box-shadow: 0 16px 40px rgba(13,51,71,0.22), 0 0 0 1px rgba(13,51,71,0.04);
        backdrop-filter: blur(16px);
        -webkit-backdrop-filter: blur(16px);
        transition: top 0.42s cubic-bezier(0.34,1.42,0.64,1), opacity 0.3s ease;
        opacity: 0;
        pointer-events: none;
        user-select: none;
        overflow: hidden;
      }
      .pm-toast.pm-toast--visible {
        top: calc(16px + env(safe-area-inset-top));
        opacity: 1;
        pointer-events: auto;
      }

      .pm-toast-icon {
        width: 42px;
        height: 42px;
        border-radius: 13px;
        display: flex;
        align-items: center;
        justify-content: center;
        flex-shrink: 0;
        font-size: 1.3rem;
        box-shadow: inset 0 0 0 1px rgba(13,51,71,0.05);
        position: relative;
        z-index: 1;
      }
      .pm-toast-icon img { width: 26px; height: 26px; object-fit: contain; display: block; }
      /* colour variants (soft pastel tint behind the emoji) */
      .pm-ti-green  { background: rgba(95,157,48,0.15); }
      .pm-ti-orange { background: rgba(230,126,34,0.15); }
      .pm-ti-blue   { background: rgba(74,144,217,0.15); }
      .pm-ti-purple { background: rgba(155,89,182,0.15); }
      .pm-ti-amber  { background: rgba(217,164,6,0.16); }

      .pm-toast-body {
        flex: 1;
        min-width: 0;
        position: relative;
        z-index: 1;
      }
      .pm-toast-top-row {
        display: flex;
        align-items: flex-start;
        justify-content: space-between;
        gap: 10px;
      }
      .pm-toast-label {
        font-size: 0.9rem;
        font-weight: 700;
        color: var(--navy-deep, #0d3347);
        line-height: 1.25;
      }
      .pm-toast-time {
        font-size: 0.66rem;
        font-weight: 600;
        color: rgba(13,51,71,0.38);
        white-space: nowrap;
        flex-shrink: 0;
        margin-top: 1px;
      }

      .pm-toast-text {
        font-size: 0.78rem;
        font-weight: 500;
        color: rgba(13,51,71,0.6);
        line-height: 1.35;
        margin-top: 2px;
        white-space: nowrap;
        overflow: hidden;
        text-overflow: ellipsis;
      }
      .pm-toast-close {
        background: none;
        border: none;
        color: rgba(13,51,71,0.3);
        cursor: pointer;
        padding: 5px;
        border-radius: 8px;
        display: flex;
        align-items: center;
        transition: color 0.15s;
        flex-shrink: 0;
        position: relative;
        z-index: 1;
      }
      .pm-toast-close:hover { color: rgba(13,51,71,0.6); }

      /* Decorative "travel stamp" - large faint icon echo, bottom-right,
         behind the text (z-index below .pm-toast-body/.pm-toast-close). */
      .pm-toast-stamp {
        position: absolute;
        right: -14px;
        bottom: -22px;
        width: 84px;
        height: 84px;
        border-radius: 50%;
        border: 1.5px dashed rgba(13,51,71,0.12);
        display: flex;
        align-items: center;
        justify-content: center;
        font-size: 2.1rem;
        opacity: 0.14;
        pointer-events: none;
        z-index: 0;
      }
      .pm-toast-stamp img { width: 46px; height: 46px; object-fit: contain; display: block; }
    `;
    document.head.appendChild(el);
  }

  // label is a translation key, not display text - resolved via tr() at
  // render time (below) so it reflects whatever language is active then,
  // not whatever was active when this module first loaded.
  const _ICONS = {
    packing:     { cls: 'pm-ti-green',  img: 'img/notif_packing.png',     label: 'notif.type.packing' },
    reminder:    { cls: 'pm-ti-blue',   img: 'img/notif_reminder.png',    label: 'notif.type.reminder' },
    alert:       { cls: 'pm-ti-orange', img: 'img/notif_alert.png',       label: 'notif.type.alert' },
    trip:        { cls: 'pm-ti-green',  img: 'img/notif_trip.png',        label: 'notif.type.trip' },
    join:        { cls: 'pm-ti-purple', img: 'img/notif_join.png',      label: 'notif.type.join' },
    social:      { cls: 'pm-ti-purple', img: 'img/notif_social.png',      label: 'notif.type.social' },
    achievement: { cls: 'pm-ti-amber',  img: 'img/notif_achievement.png', label: 'notif.type.achievement' },
    weather:     { cls: 'pm-ti-blue',   img: 'img/notif_weather.png',     label: 'notif.type.weather' },
  };

  // Toasts queue instead of interrupting each other - if two notifications
  // fire close together (e.g. a packing milestone and a weather change on
  // the same page load), the second waits for the first to finish
  // showing plus a short gap, rather than replacing it mid-read.
  const TOAST_VISIBLE_MS = 5500;
  const TOAST_GAP_MS = 700;
  const TOAST_QUEUE_MAX = 5; // defensive cap, not expected to matter in practice
  let _toastQueue = [];
  let _toastActive = false;

  function showToast(text, type, tripName) {
    if (location.pathname.endsWith('notifications.html')) return;
    if (_toastQueue.length >= TOAST_QUEUE_MAX) return;
    _toastQueue.push({ text, type, tripName });
    _advanceToastQueue();
  }

  function _advanceToastQueue() {
    if (_toastActive || !_toastQueue.length) return;
    _toastActive = true;
    const { text, type, tripName } = _toastQueue.shift();
    _renderToast(text, type, tripName);
  }

  function _dismissToast() {
    clearTimeout(_toastTimer);
    const toast = document.getElementById('pm-toast');
    if (toast) toast.classList.remove('pm-toast--visible');
    setTimeout(() => {
      _toastActive = false;
      _advanceToastQueue();
    }, TOAST_GAP_MS);
  }

  function _renderToast(text, type, tripName) {
    _injectStyles();

    let toast = document.getElementById('pm-toast');
    if (!toast) {
      toast = document.createElement('div');
      toast.id = 'pm-toast';
      toast.className = 'pm-toast';
      document.body.appendChild(toast);
    }

    const meta = _ICONS[type] || _ICONS.packing;
    const full = tripName ? `${text} — ${tripName}` : text;
    const iconHTML = meta.img ? `<img src="${meta.img}" alt="">` : meta.emoji;

    toast.innerHTML = `
      <div class="pm-toast-stamp">${iconHTML}</div>
      <div class="pm-toast-icon ${meta.cls}">${iconHTML}</div>
      <div class="pm-toast-body">
        <div class="pm-toast-top-row">
          <div class="pm-toast-label">${tr(meta.label)}</div>
          <div class="pm-toast-time">${tr('notif.time.justNow')}</div>
        </div>
        <div class="pm-toast-text" title="${full}">${full}</div>
      </div>
      <button class="pm-toast-close" aria-label="Dismiss" onclick="window.Notify._dismissToast()">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor"
          stroke-width="2.5" stroke-linecap="round">
          <line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>
        </svg>
      </button>`;

    clearTimeout(_toastTimer);
    // Force reflow so transition triggers even if already visible
    toast.classList.remove('pm-toast--visible');
    void toast.offsetWidth;
    requestAnimationFrame(() => {
      toast.classList.add('pm-toast--visible');
      _toastTimer = setTimeout(_dismissToast, TOAST_VISIBLE_MS);
    });
  }

  // ── Smart trip-context notifications ─────────────────────────────
  // Everything this generates (countdown milestones, packing-progress
  // nudges, "still not packed" reminders) is what Settings > Notifications
  // > "Packing Reminders" describes, so it's gated on that toggle
  // specifically, on top of push()'s own master "Push Notifications" gate.
  function checkTrip() {
    try {
      if (_notifSettings().reminders === false) return; // undefined/true = on (default)
      const trip = JSON.parse(localStorage.getItem('currentTrip') || 'null');
      if (!trip?.id || !trip?.destination || !trip?.fromDate) return;

      /* Escaped here, once, at the source - trip.destination is a free-text
         field any trip member can set, and it flows unescaped into both
         the stored notification feed (n.text, rendered via innerHTML in
         notifications.html's buildItemHTML) and the toast (_renderToast's
         innerHTML) below. */
      const dest  = escapeHtml(trip.destination);
      const id    = trip.id;
      const now   = Date.now();
      const start = new Date(trip.fromDate).getTime();
      const days  = Math.round((start - now) / 86400000);

      let newNotif = null;

      // ── Packing reminders — exactly three: 7 days, 3 days, 1 day before.
      // Previously this also fired at 14/2/0 days, a sub-40%-packed nudge,
      // 50%/100% milestones, and a catch-all re-firing every 36 hours -
      // far more volume than a "reminder" should be. ──
      if (days === 7) {
        const text = tr('notif.reminder.oneWeek', { destination: dest });
        if (push('reminder', text, dest, `${id}_7d`)) newNotif = { type: 'reminder', text };
      } else if (days === 3) {
        const text = tr('notif.reminder.threeDays', { destination: dest });
        if (push('alert', text, dest, `${id}_3d`)) newNotif = { type: 'alert', text };
      } else if (days === 1) {
        const text = tr('notif.reminder.tomorrow', { destination: dest });
        if (push('alert', text, dest, `${id}_1d`)) newNotif = { type: 'alert', text };
      }

      if (newNotif) showToast(newNotif.text, newNotif.type, '');
    } catch (e) {}
  }

  // ── Weather-change notifications + adaptive packing list ──────────
  // Polls the current trip destination's real forecast, derives a full
  // hot/cold/snowy/rainy/windy profile from it, and caches that as
  // pm_wx_live_{tripId} - lib/packing-items.js's buildTripProfile() reads
  // that cache and folds it into the trip profile, so the packing list
  // itself adapts (e.g. Umbrella actually gets suggested) whenever the
  // real weather shifts, not just the static destination/season guess.
  // Separately, compares against the last-seen profile to fire a
  // notification only on a genuine change. Uses the same "Packing
  // Reminders" toggle as checkTrip()'s other proactive nudges, since
  // there's no dedicated weather-notification setting.
  const WMO_RAIN_CODES = new Set([51,53,55,61,63,65,80,81,82,95,96,99]);
  const WMO_SNOW_CODES = new Set([71,73,75,77,85,86]);
  const WX_HOT_THRESHOLD  = 85; // °F max - at/above this, "hot" applies
  const WX_COLD_THRESHOLD = 45; // °F min - below this, "cold" applies
  const WX_WIND_THRESHOLD = 20; // mph max - at/above this, "windy" applies

  async function _fetchDailyForecast(city, lang, fromDate, toDate) {
    try {
      /* This feeds pm_wx_live_${tripId}, which buildTripProfile() merges
         straight into the packing suggestions (lib/packing-items.js) -
         it used to always fetch forecast_days=7 from TODAY regardless of
         when the trip actually was, so a trip a week+ away got its
         "live weather" check (and therefore its item suggestions)
         corrupted by whatever the weather happens to be doing at the
         destination right now, not during the trip. Skip entirely rather
         than fetch irrelevant data: a trip already fully in the past, or
         one that starts more than 15 days out (no real forecast exists
         that far ahead - Open-Meteo's own forecast API tops out there),
         same cutoff newTrip.html's initial fetchWeatherData() uses. */
      if (!fromDate || !toDate) return null;
      const today = new Date(); today.setHours(0, 0, 0, 0);
      const start = new Date(fromDate + 'T00:00:00');
      const end   = new Date(toDate   + 'T00:00:00');
      if (end < today) return null;
      const cutoff = new Date(today); cutoff.setDate(cutoff.getDate() + 15);
      if (start > cutoff) return null;
      const rangeStart = start < today ? today : start; // trip may already be underway
      const fmt = d => d.toISOString().split('T')[0];

      /* lang must match whatever language this destination's name was
         stored in (newTrip.html's destinationLang) - Open-Meteo's
         geocoding search only matches a name against that exact
         language's alternate-names table, confirmed empirically. */
      const g = await (await fetch(`https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(city)}&count=1&language=${lang || 'en'}`)).json();
      if (!g.results?.[0]) return null;
      const { latitude: lat, longitude: lon } = g.results[0];
      const w = await (await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&daily=weather_code,temperature_2m_max,temperature_2m_min,wind_speed_10m_max&temperature_unit=fahrenheit&wind_speed_unit=mph&timezone=auto&start_date=${fmt(rangeStart)}&end_date=${fmt(end)}`)).json();
      return w.daily || null;
    } catch { return null; }
  }

  // Any single day tripping a threshold is enough - packing has to cover
  // the worst day of the trip, not the average.
  function _deriveWeatherFlags(daily) {
    const codes = daily.weather_code || [];
    const maxT  = daily.temperature_2m_max || [];
    const minT  = daily.temperature_2m_min || [];
    const wind  = daily.wind_speed_10m_max || [];
    return {
      hot:   maxT.some(t => t >= WX_HOT_THRESHOLD),
      cold:  minT.some(t => t < WX_COLD_THRESHOLD),
      rainy: codes.some(c => WMO_RAIN_CODES.has(c)),
      snowy: codes.some(c => WMO_SNOW_CODES.has(c)),
      windy: wind.some(s => s >= WX_WIND_THRESHOLD),
    };
  }

  const _WX_CHANGE_KEYS = {
    rainy: 'notif.weather.rainy',
    snowy: 'notif.weather.snowy',
    cold:  'notif.weather.cold',
    hot:   'notif.weather.hot',
    windy: 'notif.weather.windy',
  };

  async function checkWeatherChange() {
    try {
      if (_notifSettings().reminders === false) return; // undefined/true = on (default)
      const trip = JSON.parse(localStorage.getItem('currentTrip') || 'null');
      if (!trip?.id || !trip?.destination) return;

      // Checking the forecast is a network call - only do it a few times
      // a day per trip, not on every single page load.
      const lastKey = `pm_wxcheck_${trip.id}`;
      const last = parseInt(localStorage.getItem(lastKey) || '0', 10);
      if (Date.now() - last < 6 * 3600000) return;

      const daily = await _fetchDailyForecast(trip.destination, trip.destinationLang, trip.fromDate, trip.toDate);
      if (!daily?.weather_code?.length) return;
      localStorage.setItem(lastKey, String(Date.now()));

      const curFlags = _deriveWeatherFlags(daily);
      // Always keep this fresh regardless of whether anything changed -
      // this is the live override the packing list actually reads.
      localStorage.setItem(`pm_wx_live_${trip.id}`, JSON.stringify(curFlags));

      const snapKey = `pm_wxsnapshot_${trip.id}`;
      const prevRaw = localStorage.getItem(snapKey);
      localStorage.setItem(snapKey, JSON.stringify(curFlags));
      if (!prevRaw) return; // first check for this trip - nothing to compare against yet

      let prevFlags;
      try { prevFlags = JSON.parse(prevRaw); } catch { return; }

      const dest = escapeHtml(trip.destination); // see checkTrip()'s own dest for why
      // Priority order: precipitation first (biggest packing impact), then
      // temperature swings, then wind - fire at most one notification per
      // check so one forecast refresh can't spam several toasts at once.
      let text = null, changeKey = null;
      for (const k of ['rainy', 'snowy', 'cold', 'hot', 'windy']) {
        if (curFlags[k] && !prevFlags[k]) {
          text = tr(_WX_CHANGE_KEYS[k], { destination: dest });
          changeKey = k;
          break;
        }
      }
      if (!text && !curFlags.rainy && prevFlags.rainy) {
        text = tr('notif.weather.rainyOff', { destination: dest });
        changeKey = 'rainy_off';
      }
      if (!text) return;

      const dedupId = `weather_${trip.id}_${changeKey}_${new Date().toDateString()}`;
      if (push('weather', text, dest, dedupId)) {
        showToast(text, 'weather', dest);
      }
    } catch (e) {}
  }

  // ── Bot social notifications ──────────────────────────────────────
  const _BOT_TRAVELERS = [
    { name:'Sofia Martinez',   dests:['Santorini','Havana','Lisbon','Marrakech','Kyoto'] },
    { name:'James Richardson', dests:['Tokyo','Iceland','Morocco','Sri Lanka','Patagonia'] },
    { name:'Aiko Tanaka',      dests:['Bali','Seoul','Chiang Mai','Kyoto','Reykjavik'] },
    { name:'Carlos Vega',      dests:['Nepal','Tanzania','Colombia','Cuba','Georgia'] },
    { name:'Emma Laurent',     dests:['Florence','Amsterdam','Copenhagen','Buenos Aires','New Orleans'] },
    { name:'Noah Kim',         dests:['Maldives','Hawaii','Fiji','Azores','Great Barrier Reef'] },
    { name:'Priya Sharma',     dests:['Rajasthan','Bhutan','Vietnam','Jordan','Portugal'] },
    { name:'Liam Brooks',      dests:['Banff','Patagonia','Norwegian Fjords','New Zealand','Yellowstone'] },
  ];
  const _BOT_TEMPLATE_KEYS = [
    'notif.bot.addedList', 'notif.bot.completedTrip', 'notif.bot.planning', 'notif.bot.landed',
    'notif.bot.packedFast', 'notif.bot.headingNextWeek', 'notif.bot.hiddenGem', 'notif.bot.checkedOff',
    'notif.bot.postedUpdate', 'notif.bot.sharedTip',
  ];

  // Capped to 2 per rolling 7 days (was up to 1/day = 7/week) and spaced
  // at least 2 days apart so they don't cluster together.
  function checkBotNotifs() {
    try {
      if (!_key()) return;
      const now = Date.now();
      const WEEK_MS = 7 * 24 * 3600000;
      const MIN_GAP_MS = 2 * 24 * 3600000;
      const historyKey = 'pm_bot_notif_history';
      let history = [];
      try { history = JSON.parse(localStorage.getItem(historyKey) || '[]'); } catch {}
      history = history.filter(t => now - t < WEEK_MS);
      if (history.length >= 2) return;
      const lastSent = history[history.length - 1] || 0;
      if (now - lastSent < MIN_GAP_MS) return;

      const rng = (n) => Math.floor(Math.random() * n);
      const bot  = _BOT_TRAVELERS[rng(_BOT_TRAVELERS.length)];
      const dest = bot.dests[rng(bot.dests.length)];
      const tplKey = _BOT_TEMPLATE_KEYS[rng(_BOT_TEMPLATE_KEYS.length)];
      const html = tr(tplKey, { name: bot.name, destination: dest });
      const plain = html.replace(/<[^>]+>/g, '');
      push('social', html, '', 'bot_' + now);
      setTimeout(() => showToast(plain, 'social', ''), 3000);

      history.push(now);
      localStorage.setItem(historyKey, JSON.stringify(history));
    } catch(e) {}
  }

  // ── Real social notifications: trip_members inserts/deletes ────────
  // Runs alongside the bot notifications above rather than replacing
  // them — these are the genuinely real-user-triggered social events in
  // the notification feed. Three cases share one channel:
  //   1. Someone else joined a trip I'm already on ("X joined your trip")
  //   2. I was added to a trip by its owner ("X added you to a trip") —
  //      distinguished from my OWN join_trip_by_code() call via
  //      added_by (self for a voluntary join, the owner's id otherwise)
  //      so this doesn't fire a redundant toast right after I join
  //      myself.
  //   3. I was removed from a trip — also cleans up the now-stale local
  //      cache so the trip doesn't linger in the list.
  async function _initRealSocialEvents() {
    try {
      if (typeof window._pm_sbLoaded === 'undefined' || typeof Auth === 'undefined') return;
      const sbClient = await window._pm_sbLoaded;
      if (!sbClient) return;
      const session = Auth.getSession();
      if (!session) return;
      /* session.userId is the same value this used to re-derive by
         reading the raw Supabase localStorage key directly - that read
         returns nothing on native now that the real token lives in
         Keychain instead (see auth.js). Auth.getSession() already reads
         the right store for the current platform. */
      const myUserId = session.userId;
      if (!myUserId) return;

      sbClient.channel('trip-members-notify')
        .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'trip_members' }, async payload => {
          const row = payload.new;
          if (!row) return;

          if (row.user_id === myUserId) {
            // Someone else added me — as opposed to my own voluntary join,
            // where added_by === myUserId and there's nothing to announce.
            if (!row.added_by || row.added_by === myUserId) return;
            const [members, tripRes] = await Promise.all([
              DB.getTripMembers(row.trip_id),
              sbClient.from('trips').select('data').eq('id', row.trip_id).maybeSingle(),
            ]);
            const adder = members.find(m => m.user_id === row.added_by);
            /* Both are real, freely-editable text another person controls
               (their own profile name / trip destination) - escaped here
               since this lands in n.text, rendered via innerHTML in
               notifications.html's buildItemHTML, and in the toast's own
               innerHTML below. The <strong> tag itself is intentional,
               developer-authored markup, not something to escape. */
            const name = escapeHtml(adder?.name || tr('tripPreview.aPackmate'));
            const dest = escapeHtml(tripRes?.data?.data?.destination || tr('notif.defaultTripFallback'));
            const text = tr('notif.default.addedToTrip', { name, destination: dest });
            if (push('join', text, dest, `real_added_${row.trip_id}_${myUserId}`)) {
              showToast(text, 'join', dest);
            }
            return;
          }

          const myTrips = (() => { try { return JSON.parse(localStorage.getItem('pm_trips') || '[]'); } catch { return []; } })();
          const trip = myTrips.find(t => t.id === row.trip_id);
          if (!trip) return; // not a trip I have cached — likely not mine

          const members = await DB.getTripMembers(row.trip_id);
          const joiner = members.find(m => m.user_id === row.user_id);
          const name = escapeHtml(joiner?.name || tr('tripPreview.aPackmate'));
          const dest = escapeHtml(trip.destination || tr('notif.defaultTripFallback'));
          const text = tr('notif.default.joinedYourTrip', { name, destination: dest });
          if (push('join', text, dest, `real_join_${row.trip_id}_${row.user_id}`)) {
            showToast(text, 'join', dest);
          }
        })
        .on('postgres_changes', { event: 'DELETE', schema: 'public', table: 'trip_members' }, payload => {
          const row = payload.old;
          if (!row || row.user_id !== myUserId) return; // only care about my own removal

          const myTrips = (() => { try { return JSON.parse(localStorage.getItem('pm_trips') || '[]'); } catch { return []; } })();

          // Cleans up the now-stale local cache so the trip doesn't linger
          // in the list - no notification for this one, per product
          // decision (the trip just quietly disappears).
          try {
            const remaining = myTrips.filter(t => t.id !== row.trip_id);
            localStorage.setItem('pm_trips', JSON.stringify(remaining));
            const current = JSON.parse(localStorage.getItem('currentTrip') || 'null');
            if (current?.id === row.trip_id) localStorage.removeItem('currentTrip');
          } catch {}
        })
        .subscribe();
    } catch(e) {}
  }

  // ── Catch-up: real events missed while this browser wasn't open ────
  // The Realtime listener above only fires while a page is actively
  // subscribed — if you were added or removed while offline, you'd
  // never hear about it and (for removal) the trip would just quietly
  // vanish next time you looked, with no explanation. Runs once per
  // page load; cheap, since both queries filter to rows where
  // user_id = me and RLS already scopes the select to that.
  async function _catchUpMissedEvents() {
    try {
      if (typeof window._pm_sbLoaded === 'undefined' || typeof Auth === 'undefined') return;
      const sbClient = await window._pm_sbLoaded;
      if (!sbClient) return;
      const session = Auth.getSession();
      if (!session) return;
      /* See _initRealSocialEvents()'s identical fix for why this no longer
         reads the raw Supabase localStorage key directly. */
      const myUserId = session.userId;
      if (!myUserId) return;

      const lastCheckKey = 'pm_notif_lastcheck_' + myUserId;
      const lastCheck = localStorage.getItem(lastCheckKey) || new Date(Date.now() - 7 * 86400000).toISOString();
      const nowIso = new Date().toISOString();

      // ── Trips I was added to by someone else since I last checked ──
      const { data: added } = await sbClient
        .from('trip_members')
        .select('trip_id, added_by, joined_at')
        .eq('user_id', myUserId)
        .neq('added_by', myUserId)
        .gt('joined_at', lastCheck);

      for (const row of (added || [])) {
        const [members, tripRes] = await Promise.all([
          DB.getTripMembers(row.trip_id),
          sbClient.from('trips').select('data').eq('id', row.trip_id).maybeSingle(),
        ]);
        const adder = members.find(m => m.user_id === row.added_by);
        const name = escapeHtml(adder?.name || tr('tripPreview.aPackmate')); // see _initRealSocialEvents()'s own name/dest for why
        const dest = escapeHtml(tripRes?.data?.data?.destination || tr('notif.defaultTripFallback'));
        push('join', tr('notif.default.addedToTrip', { name, destination: dest }), dest, `real_added_${row.trip_id}_${myUserId}`);
      }

      // ── Trips I had cached that I'm silently no longer a member of ──
      const myTrips = (() => { try { return JSON.parse(localStorage.getItem('pm_trips') || '[]'); } catch { return []; } })();
      if (myTrips.length) {
        const { data: stillMember } = await sbClient.from('trip_members').select('trip_id').eq('user_id', myUserId);
        const stillIds = new Set((stillMember || []).map(r => r.trip_id));
        const goneMissing = myTrips.filter(t => !stillIds.has(t.id));

        if (goneMissing.length) {
          // No notification for these, per product decision - just clean
          // up the stale local cache so removed trips quietly disappear.
          localStorage.setItem('pm_trips', JSON.stringify(myTrips.filter(t => stillIds.has(t.id))));
          const current = JSON.parse(localStorage.getItem('currentTrip') || 'null');
          if (current && !stillIds.has(current.id)) localStorage.removeItem('currentTrip');
        }
      }

      localStorage.setItem(lastCheckKey, nowIso);
    } catch (e) {}
  }

  // ── Init ─────────────────────────────────────────────────────────
  function init() {
    _injectStyles();
    checkTrip();
    checkWeatherChange();
    checkBotNotifs();
    _initRealSocialEvents();
    _catchUpMissedEvents();
    // Bell badge runs after a tick so DOM is fully rendered
    setTimeout(updateBell, 0);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }

  // ── Public API ───────────────────────────────────────────────────
  window.Notify = { push, showToast, unreadCount, updateBell, checkTrip, checkWeatherChange, _dismissToast };
})();
