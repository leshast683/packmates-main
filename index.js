    /* ── Auth guard ── */
    const _pmAuthed = Auth.requireAuth('welcome.html');

    /* Translate the static shell now; JS-rendered sections below (bento
       grid, weather card, etc.) already call tr() directly in their own
       template strings, so they don't need a second pass here. */
    if (_pmAuthed) applyTranslations();

    /* App-only: capacitor.config.json sets SplashScreen.launchAutoHide to
       false so it stays up until explicitly hidden - welcome.html hides it
       once its own assets are ready, but an already-logged-in user landing
       directly on index.html (the common case: reopening the app) needs
       this page to hide it instead, since welcome.html is never reached.
       Only fires when requireAuth actually passed - if it's about to
       redirect to welcome.html instead, hiding here first would flash this
       page's own loading state before that redirect completes. */
    if (_pmAuthed && window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform() && window.Capacitor.Plugins && window.Capacitor.Plugins.SplashScreen) {
      window.Capacitor.Plugins.SplashScreen.hide();
    }

    /* ── Non-blocking "verify your email" reminder ──
       Signup no longer requires confirming email before using the app
       (see Auth.requireAuth()) - this is purely an unobtrusive nudge,
       dismissible, never shown again once dismissed, and never blocks
       anything regardless of whether the user ever acts on it. */
    (function () {
      if (!_pmAuthed || Auth.isEmailConfirmed() !== false) return;
      const dismissKey = 'pm_verify_banner_dismissed';
      if (localStorage.getItem(dismissKey) === '1') return;
      const el = document.getElementById('verifyEmailBanner');
      if (!el) return;
      const session = Auth.getSession();
      el.innerHTML = `
        <div style="display:flex;align-items:center;gap:10px;background:#fdf3e2;border:1px solid #f0d9a6;border-radius:14px;padding:12px 14px;margin-bottom:16px;font-size:0.78rem;color:#7a5411;">
          <span style="flex:1;">${session?.email ? tr('dash.verifyEmail.withEmail', { email: session.email }) : tr('dash.verifyEmail.noEmail')}</span>
          <a href="#" id="verifyResendLink" style="color:#7a5411;font-weight:700;text-decoration:underline;white-space:nowrap;flex-shrink:0;">${tr('dash.verifyEmail.resend')}</a>
          <button id="verifyDismissBtn" aria-label="${tr('dash.verifyEmail.dismiss')}" style="background:none;border:none;color:#7a5411;font-size:1rem;cursor:pointer;line-height:1;padding:0 2px;flex-shrink:0;">&times;</button>
        </div>`;
      document.getElementById('verifyDismissBtn').onclick = () => {
        localStorage.setItem(dismissKey, '1');
        el.innerHTML = '';
      };
      document.getElementById('verifyResendLink').onclick = async (e) => {
        e.preventDefault();
        const link = e.currentTarget;
        link.textContent = tr('login.sending');
        const result = await Auth.resendConfirmation(session?.email || '');
        link.textContent = result.success ? tr('dash.verifyEmail.sent') : tr('login.tryAgain');
      };
    })();

    /* Header avatar/notification-bell aren't .bottom-nav buttons, so the
       app-shell's own click interception never sees them — without this
       they'd fall through to a real location.href and tear the whole
       iframe-tab shell down for what should be an instant tab switch.
       window.top (not window) because this same index.html can also be
       running as one of the shell's own embedded background tabs, in
       which case PmAppShell only exists on the actual host document. */
    function pmGoTab(page) {
      if (window.top && window.top.PmAppShell && window.top.PmAppShell.switchTab) {
        window.top.PmAppShell.switchTab(page);
      } else {
        // window.top, not location: if this copy of index.html is showing
        // via lib/auth-flow.js's #pmAuthFlow reveal, it's still technically
        // an iframe (app-shell.js stays inert there on purpose) - a plain
        // location.href would navigate only that iframe to a page with no
        // #pmAuthFlow marker of its own, which loses its bottom-nav. Always
        // break out to a real top-level navigation instead; harmless when
        // this already *is* the top level (window.top === window there).
        window.top.location.href = page;
      }
    }

    /* ── Custom confirm modal — replaces the plain OS confirm() dialog with
       one that matches the app's own design. A DOM-based modal like this
       has no "user activation" lifetime the way window.confirm() does, so
       it's also just more robust than the native dialog, not only nicer
       looking. */
    function showConfirmModal({ title, message, okLabel = 'Delete', danger = true }) {
      return new Promise((resolve) => {
        const backdrop = document.getElementById('confirmBackdrop');
        document.getElementById('confirmTitle').textContent = title;
        document.getElementById('confirmMessage').textContent = message;
        const okBtn = document.getElementById('confirmOkBtn');
        okBtn.textContent = okLabel;
        okBtn.classList.toggle('confirm-btn--danger', danger);
        const cancelBtn = document.getElementById('confirmCancelBtn');

        const cleanup = (result) => {
          backdrop.classList.remove('open');
          okBtn.removeEventListener('click', onOk);
          cancelBtn.removeEventListener('click', onCancel);
          backdrop.removeEventListener('click', onBackdropClick);
          document.removeEventListener('keydown', onKeydown);
          resolve(result);
        };
        const onOk = () => cleanup(true);
        const onCancel = () => cleanup(false);
        const onBackdropClick = (e) => { if (e.target === backdrop) cleanup(false); };
        const onKeydown = (e) => { if (e.key === 'Escape') cleanup(false); };

        okBtn.addEventListener('click', onOk);
        cancelBtn.addEventListener('click', onCancel);
        backdrop.addEventListener('click', onBackdropClick);
        document.addEventListener('keydown', onKeydown);
        backdrop.classList.add('open');
      });
    }

    /* ── Greeting ── */
    const session = Auth.getSession();
    const rawName = session?.name?.split(' ')[0] || tr('profile.hero.travelerFallback');
    const firstName = rawName.charAt(0).toUpperCase() + rawName.slice(1).toLowerCase();
    const h = new Date().getHours();
    const timeOfDay = h < 12 ? 'morning' : h < 18 ? 'afternoon' : 'evening';
    const greetWord = tr('dash.greeting.' + timeOfDay);
    document.getElementById('greetingText').textContent = greetWord;
    document.getElementById('greetingName').textContent = firstName;
    const greetingIcon = document.getElementById('greetingIcon');
    greetingIcon.src = `img/${timeOfDay}.png`;
    greetingIcon.alt = timeOfDay;
    greetingIcon.style.display = '';

    /* ── Header avatar (same source as profile.html's own avatar) ── */
    (function loadHeaderAvatar() {
      let photo = null;
      try { photo = JSON.parse(localStorage.getItem('pm_profile') || '{}').avatar || null; } catch {}
      const el = document.getElementById('dashAvatar');
      if (photo) {
        document.getElementById('dashAvatarImg').src = photo;
        el.classList.add('has-photo');
      } else {
        const fullName = session?.name || firstName;
        document.getElementById('dashAvatarInitials').textContent =
          fullName.split(' ').map(w => w[0]).join('').slice(0, 2).toUpperCase();
      }
    })();

    /* ── Home search autocomplete ── */
    let homeAcTimer;

    async function homeFetchSuggestions(q) {
      try {
        const res  = await fetch(`https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(q)}&count=12&language=${getLang()}&format=json`);
        const data = await res.json();
        return (data.results || [])
          .filter(r => { const fc = r.feature_code || ''; return fc.startsWith('PPL') || fc === 'PPLC'; })
          .slice(0, 6);
      } catch { return []; }
    }

    function homeShowDd(results) {
      const dd = document.getElementById('homeSearchDd');
      if (!results.length) { dd.style.display = 'none'; return; }
      dd.innerHTML = results.map(r => {
        const sub = [r.admin1, r.country].filter(Boolean).join(', ');
        return `<div class="home-ac-item" onmousedown="homePickDest('${r.name.replace(/'/g, "\\'")}')">
          <div class="home-ac-pin"><svg viewBox="0 0 24 24"><path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0118 0z"/><circle cx="12" cy="10" r="3"/></svg></div>
          <div><div class="home-ac-main">${r.name}</div>${sub ? `<div class="home-ac-sub">${sub}</div>` : ''}</div>
        </div>`;
      }).join('');
      dd.style.display = '';
    }

    function homeHideDd() {
      const dd = document.getElementById('homeSearchDd');
      if (dd) dd.style.display = 'none';
    }

    function homePickDest(name) {
      localStorage.setItem('exploreDestination', name);
      window.top.location.href = 'newTrip.html';
    }
    window.homePickDest = homePickDest;

    document.getElementById('homeSearchInput').addEventListener('input', e => {
      const q = e.target.value.trim();
      clearTimeout(homeAcTimer);
      if (!q) { homeHideDd(); return; }
      homeAcTimer = setTimeout(async () => {
        const results = await homeFetchSuggestions(q);
        homeShowDd(results);
      }, 260);
    });

    document.getElementById('homeSearchInput').addEventListener('blur', () => {
      setTimeout(homeHideDd, 160);
    });

    document.getElementById('homeSearchInput').addEventListener('keydown', e => {
      if (e.key === 'Escape') homeHideDd();
    });

    /* ── Trip management ── */
    function switchToTrip(tripId) {
      const trips = JSON.parse(localStorage.getItem('pm_trips') || '[]');
      const target = trips.find(t => t.id === tripId);
      if (!target) return;
      localStorage.setItem('currentTrip', JSON.stringify(target));
      location.reload();
    }
    function shareTrip(tripId) {
      const trips = JSON.parse(localStorage.getItem('pm_trips') || '[]');
      const t = trips.find(x => x.id === tripId);
      if (!t) return;
      // Joining must add the recipient as a real member of THIS SAME trip
      // (joinTrip.html's invite-code flow -> DB.joinTripByCode(), same
      // trip_id) - the same link tripPreview.html's and packing-list.html's
      // own "Share" buttons already use. This used to instead encode a
      // base64 snapshot of packRaw.itemState and have the recipient "join"
      // by creating a brand new, independently-owned trip seeded from that
      // snapshot, so nothing either person packed afterward ever reached
      // the other person - the exact bug a reviewer caught testing with
      // two accounts.
      const code = t.inviteCode || t.id;
      const url = `${location.origin}/joinTrip.html?code=${encodeURIComponent(code)}`;
      // Show share sheet or copy to clipboard
      if (navigator.share) {
        navigator.share({ title: tr('pack.share.nativeTitle', { destination: t.destination }), text: tr('pack.share.nativeText', { destination: t.destination }), url }).catch(() => {});
      } else {
        navigator.clipboard.writeText(url).then(() => toast(tr('dash.shareToast.copied'))).catch(() => {
          prompt('Copy this link:', url);
        });
      }
    }
    async function deleteTrip(tripId) {
      const trips = JSON.parse(localStorage.getItem('pm_trips') || '[]');
      const target = trips.find(t => t.id === tripId);
      if (!target) return;

      const myId = Auth.getSession()?.userId;
      /* Trips cached before _ownerId existed won't have it — treat as
         owner (matches the original solo-owner assumption) rather than
         showing an unnecessarily scary "you can't undo this" for what
         might just be your own trip. */
      const isOwner = !target._ownerId || target._ownerId === myId;

      /* Unlike window.confirm(), this custom modal has no "user activation"
         expiry — Safari only silently drops the *native* dialog after an
         await, so it's safe to do the async member-count lookup first here
         and get the richer "N other packmates will lose access" message
         back. */
      let warning = isOwner
        ? tr('dash.confirm.deleteWarning', { destination: target.destination })
        : tr('dash.confirm.leaveWarning', { destination: target.destination });
      if (isOwner) {
        const members = await DB.getTripMembers(tripId);
        const othersCount = members.filter(m => m.user_id !== myId).length;
        if (othersCount > 0) {
          warning = tr(othersCount !== 1 ? 'dash.confirm.deleteWarningSharedPlural' : 'dash.confirm.deleteWarningSharedSingular', { destination: target.destination, count: othersCount });
        }
      }
      const confirmed = await showConfirmModal({
        title: isOwner ? tr('dash.confirm.deleteTitle') : tr('dash.confirm.leaveTitle'),
        message: warning,
        okLabel: isOwner ? tr('dash.confirm.deleteOk') : tr('dash.confirm.leaveOk'),
      });
      if (!confirmed) return;

      const result = await DB.deleteTrip(tripId);
      if (!result.success) {
        alert(tr('dash.error.deleteFailed'));
        return;
      }
      location.reload();
    }

    /* ── Helpers ── */
    const fmt = d => { if (!d) return ''; const [y,m,day] = d.split('-'); return `${+m}/${+day}/${y}`; };
    const daysTo = s => s ? Math.ceil((new Date(s) - Date.now()) / 86400000) : null;
    function toast(msg) {
      const el = document.getElementById('toast');
      el.textContent = msg; el.classList.add('toast--visible');
      setTimeout(() => el.classList.remove('toast--visible'), 2600);
    }

    const AVATAR_COLORS = ['#5f9d30','#4a90d9','#e67e22','#9b59b6','#e74c3c','#1abc9c'];

    /* ── Weather ── */
    const WMO = {0:'☀️',1:'🌤️',2:'⛅',3:'☁️',45:'🌫️',48:'🌫️',51:'🌦️',53:'🌦️',55:'🌧️',61:'🌧️',63:'🌧️',65:'🌧️',71:'🌨️',73:'🌨️',75:'❄️',80:'🌦️',81:'🌧️',82:'⛈️',95:'⛈️',96:'⛈️',99:'⛈️'};
    const WMO_LABEL_KEY = {0:'sunny',1:'mostlySunny',2:'partlyCloudy',3:'cloudy',45:'foggy',48:'foggy',51:'lightDrizzle',53:'drizzle',55:'drizzle',61:'lightRain',63:'rain',65:'heavyRain',71:'lightSnow',73:'snow',75:'heavySnow',80:'showers',81:'showers',82:'heavyShowers',95:'thunderstorm',96:'thunderstorm',99:'thunderstorm'};

    function wxAnimClass(code) {
      if (code === 0 || code === 1)                          return 'wx-sunny';
      if (code === 2 || code === 3)                          return 'wx-cloudy';
      if (code === 45 || code === 48)                        return 'wx-foggy';
      if (code >= 51 && code <= 67)                          return 'wx-rainy';
      if (code >= 71 && code <= 77)                          return 'wx-snowy';
      if (code >= 80 && code <= 82)                          return 'wx-rainy';
      if (code >= 95 && code <= 99)                          return 'wx-stormy';
      return 'wx-idle';
    }

    async function fetchWeather(city, lang, fromDate, toDate) {
      /* Cache key includes the UI language, not just the city - the
         cached payload bakes in display text (day-of-week labels via
         dateLocale()), so a language switch needs its own cache entry
         instead of reusing one rendered in the previous language for up
         to WX_TTL. Also includes the trip's dates now, since the day row
         itself is trip-dated below - a different trip to the same city
         needs its own cache entry instead of reusing a forecast rendered
         for different travel dates. */
      const cacheKey = 'pm_wx_' + city.toLowerCase().replace(/\s+/g, '_') + '_' + getLang() + '_' + (fromDate || '') + '_' + (toDate || '');
      const WX_TTL = 15 * 60 * 1000;
      try {
        const cached = JSON.parse(localStorage.getItem(cacheKey) || 'null');
        if (cached && Date.now() - cached.ts < WX_TTL) return cached.data;
      } catch {}
      try {
        /* lang must match whatever language this destination's name was
           stored in (newTrip.html's destinationLang) - Open-Meteo's
           geocoding search only matches a name against that exact
           language's alternate-names table, confirmed empirically. */
        const g = await (await fetch(`https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(city)}&count=1&language=${lang || 'en'}`)).json();
        if (!g.results?.[0]) return null;
        const {latitude:lat, longitude:lon} = g.results[0];

        /* The day-by-day row below has to show weather DURING the trip,
           not just whatever the next 7 days from right now happen to be -
           that used to make a trip a week+ out look like it'd be the
           destination's current cold snap the whole time, when the
           packing list's own weatherTags (newTrip.html, captured for
           these same dates at trip creation) could show something
           completely different for the actual travel dates. Same 15-day-
           ahead cutoff as that initial fetch - Open-Meteo's forecast API
           doesn't have real data past that, and no trip dates (or dates
           out of that range) falls back to the previous "today onward"
           behavior rather than showing nothing. */
        const todayStr = new Date().toISOString().split('T')[0];
        let dateParams = 'forecast_days=7';
        if (fromDate && toDate) {
          const today = new Date(); today.setHours(0, 0, 0, 0);
          const start = new Date(fromDate + 'T00:00:00');
          const end   = new Date(toDate   + 'T00:00:00');
          const cutoff = new Date(today); cutoff.setDate(cutoff.getDate() + 15);
          if (end >= today && start <= cutoff) {
            const rangeStart = start < today ? today : start; // trip may already be underway
            /* ...and clamp the END to the cutoff too. Only the start was
               checked, so a trip that begins inside the 15-day window but
               ends outside it (e.g. today+12 to today+16) sent an
               end_date Open-Meteo rejects outright:
                 "Parameter 'end_date' is out of allowed range"
               That's an HTTP 400, so `w.current` came back undefined, the
               destructure below threw, and the catch turned the entire
               widget into "Unavailable" — no temperature, no feels-like,
               no humidity, no wind — for a city whose weather was
               perfectly available. Showing the in-range part of the trip
               is strictly better than showing nothing. */
            const rangeEnd = end > cutoff ? cutoff : end;
            const fmt = dt => dt.toISOString().split('T')[0];
            dateParams = `start_date=${fmt(rangeStart)}&end_date=${fmt(rangeEnd)}`;
          }
        }
        const w = await (await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m&daily=weather_code,temperature_2m_max,temperature_2m_min&temperature_unit=fahrenheit&wind_speed_unit=mph&timezone=auto&${dateParams}`)).json();
        const c = w.current;
        const d = w.daily;
        const days = (d?.time || []).map((dateStr, i) => ({
          isToday: dateStr === todayStr,
          label: dateStr === todayStr ? tr('dash.weather.today') : new Date(dateStr + 'T12:00').toLocaleDateString(dateLocale(), { weekday: 'short' }),
          code: d.weather_code[i],
          icon: WMO[d.weather_code[i]] || '🌡️',
          hi: Math.round(d.temperature_2m_max[i]),
          lo: Math.round(d.temperature_2m_min[i]),
        }));
        const data = {
          temp: Math.round(c.temperature_2m),
          feelsLike: Math.round(c.apparent_temperature),
          humidity: Math.round(c.relative_humidity_2m),
          wind: Math.round(c.wind_speed_10m),
          icon: WMO[c.weather_code] || '🌡️',
          code: c.weather_code,
          days,
        };
        try { localStorage.setItem(cacheKey, JSON.stringify({ data, ts: Date.now() })); } catch {}
        return data;
      } catch { return null; }
    }

    /* ── Progress ring ── */
    let _ringId = 0;
    function ring(pct, size=80, stroke=6) {
      const id   = 'rg' + (++_ringId);
      const r    = (size - stroke) / 2;
      const circ = 2 * Math.PI * r;
      const dash = (pct / 100) * circ;
      const big  = size >= 90;
      const glow = big ? ' style="filter:drop-shadow(0 0 10px rgba(95,157,48,0.45))"' : '';
      const cy1  = size / 2 + (big ? -4 : 5);
      const cy2  = size / 2 + 11;
      const targetOffset = circ - dash;
      return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}"${glow}>
        <defs>
          <linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stop-color="#7cc63e"/>
            <stop offset="100%" stop-color="#4d8225"/>
          </linearGradient>
        </defs>
        <circle cx="${size/2}" cy="${size/2}" r="${r}" fill="none" stroke="rgba(255,255,255,0.09)" stroke-width="${stroke}"/>
        <circle class="ring-arc" cx="${size/2}" cy="${size/2}" r="${r}" fill="none" stroke="url(#${id})" stroke-width="${stroke}"
          stroke-dasharray="${circ}"
          stroke-linecap="round" transform="rotate(-90 ${size/2} ${size/2})"
          data-target="${targetOffset}"
          style="stroke-dashoffset:${circ}"/>
        <text x="${size/2}" y="${cy1}" text-anchor="middle" fill="white"
          font-size="${big?15:13}" font-weight="700" font-family="Montserrat,sans-serif">${pct}%</text>
        ${big ? `<text x="${size/2}" y="${cy2}" text-anchor="middle" fill="rgba(255,255,255,0.38)"
          font-size="8" font-weight="700" font-family="Montserrat,sans-serif" letter-spacing="1">PACKED</text>` : ''}
      </svg>`;
    }

    /* ── Data ── */
    const trip      = JSON.parse(localStorage.getItem('currentTrip') || 'null');
    const _packRaw  = trip?.id ? JSON.parse(localStorage.getItem(`pm_pack_${trip.id}`) || '{}') : {};
    const packState = Object.fromEntries(
        Object.entries(_packRaw.itemState || {}).map(([k, v]) => [k, !!v?.packed])
    );
    const hasTrip   = !!trip?.destination;
    const bento     = document.getElementById('bentoGrid');
    // App-only: the Quick Actions card (New Trip / Packing List / Trip
    // Details / Discover / Join Trip) just duplicates what's already one
    // tap away in the app's persistent bottom nav — redundant there in a
    // way it isn't on desktop/web, which has no equivalent nav. Website
    // unaffected.
    // Also true when loaded via lib/auth-flow.js's post-login reveal
    // (marked with #pmAuthFlow) — that iframe is a final destination, not
    // one of lib/app-shell.js's own tabs, so the usual Capacitor bridge
    // check ought to still hold there, but this is a defensive fallback
    // in case bridge injection into that particular iframe ever proves
    // less reliable than it is for the shell's own tab iframes.
    const _isNativeOrAuthFlow = !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) || location.hash === '#pmAuthFlow';

    // Permanent, self-contained guard against the Quick Actions card ever
    // staying visible in the app - independent of both the timing race
    // below (how long Capacitor's bridge takes to attach) and of
    // capacitor-nav.js's own cleanup (which only runs when this page is
    // the app-shell's host document, not when it's loaded as one of the
    // shell's background tab iframes, and reported still missing some
    // real-world cases even on the host). Re-checks native status at the
    // moment of insertion rather than at setup time, and keeps watching
    // for as long as the page is alive, so no fixed delay can ever be
    // "too short" again.
    if (bento) {
      // Mobile web (<=640px) shows the same persistent bottom nav as the
      // app (see style.css's @media max-width:640px), so Quick Actions is
      // just as redundant there as it is natively - same reasoning, wider net.
      const _qaCheckNative = () => (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) || location.hash === '#pmAuthFlow' || window.innerWidth <= 640;
      const _qaRemoveIfNative = () => {
        if (!_qaCheckNative()) return;
        const qa = document.getElementById('quickActionsCard');
        if (qa) qa.remove();
      };
      window.addEventListener('resize', _qaRemoveIfNative);
      // MutationObserver alone isn't enough: it only re-checks native
      // status at the exact moment something else mutates the grid. If
      // Capacitor's bridge attaches later with no further mutations
      // happening (observed on a real device right after a fresh
      // signup, likely under heavier startup load than usual), nothing
      // ever triggers the check again and the card is stuck forever
      // despite the bridge eventually being ready. A bounded interval
      // check covers that gap regardless of bridge timing.
      new MutationObserver(_qaRemoveIfNative).observe(bento, { childList: true });
      let _qaTicks = 0;
      const _qaInterval = setInterval(() => {
        _qaRemoveIfNative();
        if (++_qaTicks >= 30) clearInterval(_qaInterval); // ~15s at 500ms
      }, 500);
    }

    // App-only: this "what is Packmates AI" blurb exists for first-time
    // web visitors (SEO/context on desktop and mobile web) - redundant
    // inside the installed app, where the person already has it. Unlike
    // the Quick Actions guard above, a narrow mobile-web viewport should
    // NOT hide this (it's wanted on mobile web, just not in the native
    // shell), so this deliberately omits the innerWidth<=640 check.
    //
    // Starts hidden (inline style) and is only ever *revealed* here once
    // confirmed non-native, rather than starting visible and racing to
    // remove it on native - Capacitor's bridge can attach after this
    // script already ran, so detecting "native" needs a time-bounded
    // retry loop, but detecting "not native" doesn't (window.Capacitor's
    // absence is certain on a real web load, no bridge to wait for). That
    // asymmetry means defaulting to hidden fails safe: if this is native
    // and the bridge is ever slow enough to outlast the retry window, the
    // blurb now stays hidden (correct) instead of getting stuck visible
    // forever, which is what happened when this started visible and the
    // remove-if-native check lost that race - most reliably reproduced by
    // switching languages a few times in a row (each one a fresh top-
    // level reload of this page, re-running this whole script).
    (function () {
      const el = document.getElementById('dashAboutBlurb');
      if (!el) return;
      const _checkNative = () => (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) || location.hash === '#pmAuthFlow';
      const _revealIfWeb = () => { if (!_checkNative()) { el.style.display = ''; clearInterval(_interval); } };
      let _ticks = 0;
      const _interval = setInterval(() => {
        _revealIfWeb();
        if (++_ticks >= 30) clearInterval(_interval); // ~15s at 500ms - still hidden after this stays hidden (native)
      }, 500);
      _revealIfWeb();
    })();

    const allKeys        = Object.keys(packState);
    const packedKeys     = allKeys.filter(k => packState[k]);
    // Use full suggested count (including dismissed) so packing 4/68 shows ~6%, not 100%
    const totalSuggested = _packRaw.totalSuggested || _packRaw.suggestedTotal || allKeys.length;
    const pct            = PackingMath.calcPackedPct(packedKeys.length, totalSuggested);

    const isPastTrip   = hasTrip && trip.toDate ? new Date(trip.toDate + 'T23:59:59') < new Date() : false;
    const days         = hasTrip ? daysTo(trip.fromDate) : null;
    const countdownNum = !hasTrip ? '—' : days === null ? '—' : days > 0 ? days : days === 0 ? '0' : '✓';
    const countdownUnit= !hasTrip ? 'no trip yet' : days === null ? '' : days > 0 ? 'days away' : days === 0 ? 'today!' : 'underway';
    const chips        = hasTrip ? (trip.activityCategories||[]).slice(0,5).map(a=>`<span class="bc-hero-chip">${tCategory(a)}</span>`).join('') : '';

    /* ── Pre-compute nudge link ── */
    const nudgeLink = hasTrip ? 'packing-list.html' : 'newTrip.html';

    /* ── Always render full bento ── */
    bento.innerHTML = `
      <!-- HERO -->
      <div class="bc bc-hero" id="heroCard" style="cursor:${hasTrip?'pointer':'default'}">
        ${hasTrip && trip.imageUrl ? `<div class="bc-hero-img" id="heroBg" style="background-image:url('${trip.imageUrl}')"></div>` : '<div class="bc-hero-img" id="heroBg"></div>'}
        <div class="bc-hero-overlay"></div>

        ${!hasTrip ? `
        <div style="position:relative;z-index:2;height:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:16px;padding:32px;text-align:center;">
          <img src="img/appIcon.png" alt="Packmates AI" style="width:72px;height:72px;border-radius:18px;box-shadow:0 8px 24px rgba(0,0,0,0.3);object-fit:cover;">
          <div>
            <div style="font-family:'Blauer Nue',sans-serif;font-size:1.6rem;font-weight:700;color:#fff;letter-spacing:-0.02em;margin-bottom:6px;">${tr('dash.hero.noTripTitle')}</div>
            <div style="font-size:0.8rem;color:rgba(255,255,255,0.5);max-width:280px;line-height:1.6;">${tr('dash.hero.noTripSubtitle')}</div>
          </div>
          <button onclick="window.top.location.href='newTrip.html'" style="padding:12px 28px;background:var(--green);color:#fff;border:none;border-radius:10px;font-family:'Montserrat',sans-serif;font-size:0.82rem;font-weight:700;cursor:pointer;display:inline-flex;align-items:center;gap:8px;transition:background 0.2s,transform 0.2s;" onmouseover="this.style.background='#4d8225';this.style.transform='translateY(-1px)'" onmouseout="this.style.background='#5f9d30';this.style.transform=''">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="2.5" stroke-linecap="round"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
            ${tr('dash.hero.createFirstTrip')}
          </button>
        </div>` : `
        <!-- Active trip hero -->
        <div class="bc-hero-tag bc-hero-tag--corner${isPastTrip ? ' bc-hero-tag--past' : ''}">${isPastTrip ? tr('dash.pastTrip') : tr('dash.activeTripFull')}</div>
        <button class="bc-hero-btn bc-hero-btn--corner" id="shareBtn">
          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/><line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/></svg>
          ${tr('dash.share')}
        </button>
        <div class="bc-hero-body">
          <div class="bc-hero-left">
            <div class="bc-hero-dest">${trip.name || trip.destination}</div>
            <div class="bc-hero-location"><svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor"><path d="M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zm0 9.5c-1.38 0-2.5-1.12-2.5-2.5s1.12-2.5 2.5-2.5 2.5 1.12 2.5 2.5-1.12 2.5-2.5 2.5z"/></svg>${trip.destination}</div>
            <div class="bc-hero-dates">${trip.fromDate && trip.toDate ? `${fmt(trip.fromDate)} — ${fmt(trip.toDate)}` : tr('dash.datesNotSet')}</div>
          </div>
          <div class="bc-hero-right">
            ${ring(pct, 96, 7)}
            <div class="bc-hero-ring-label">${totalSuggested > 0 ? tr('dash.hero.itemsPackedLabel', { packed: packedKeys.length, total: totalSuggested }) : tr('dash.hero.noItemsYet')}</div>
          </div>
        </div>
        ${chips ? `<div class="bc-hero-chips bc-hero-chips--bottom">${chips}</div>` : ''}`}
      </div>

      <!-- COUNTDOWN / BOARDING PASS -->
      <div class="bc bc-countdown">${(() => {
        /* trip.airline is the full PACKMATES_AIRLINES entry
           ({name,iata,carry,checked}) when saved by this web app's own
           newTrip.html - but the iOS app only ever saves the airline's
           *name* as a plain string (NewTripViewModel.save()'s
           `airline: selectedAirline?.name`), and trips are shared across
           both platforms via the same Supabase row. A string here doesn't
           have .carry/.checked, which previously threw synchronously and
           silently killed every later section of this script (stats,
           Others Also Packed, Explore Destinations, Your Trips) for any
           account whose current trip had an airline picked on iOS - this
           looks up the real entry by name either way. */
        const airlineName = typeof trip?.airline === 'string' ? trip.airline : (trip?.airline?.name || null);
        const airline = airlineName ? (PACKMATES_AIRLINES.find(a => a.name === airlineName) || null) : null;
        const baggageRows = airline ? `
          <div class="bc-board-bag-row">
            <span class="bc-board-bag-label">${tr('newTrip.carryOn')}</span>
            <span class="bc-board-bag-val">${airline.carry.dims}</span>
            ${airline.carry.weight !== 'No limit' ? `<span class="bc-board-bag-fee">${tAirlineValue(airline.carry.weight)}</span>` : ''}
          </div>
          <div class="bc-board-bag-row">
            <span class="bc-board-bag-label">${tr('newTrip.checked')}</span>
            <span class="bc-board-bag-val">${airline.checked.weight}</span>
            <span class="bc-board-bag-fee">${tAirlineValue(airline.checked.fee)}</span>
          </div>` : `
          <div class="bc-board-bag-row">
            <span class="bc-board-bag-label">${tr('newTrip.carryOn')}</span>
            <span class="bc-board-bag-val">56×36×23 cm</span>
          </div>
          <div class="bc-board-bag-row">
            <span class="bc-board-bag-label">${tr('newTrip.checked')}</span>
            <span class="bc-board-bag-val">23 kg / 50 lbs</span>
            <span class="bc-board-bag-fee" style="background:rgba(0,0,0,0.04);color:var(--text-3);">${tr('dash.board.typical')}</span>
          </div>
          <div style="font-size:0.6rem;color:var(--text-3);margin-top:2px;">${tr('dash.board.addAirlineHint')}</div>`;
        return `
          <div class="bc-lug-top">
            <div class="bc-lug-header">
              <div class="bc-label"><span class="bc-label-dot" style="background:#f59e0b;box-shadow:0 0 6px rgba(245,158,11,0.5)"></span>${tr('dash.board.luggage')}</div>
              ${airline ? `<div class="bc-board-airline" style="margin-bottom:0">
                <div class="bc-board-airline-logo">
                  <img src="https://www.gstatic.com/flights/airline_logos/70px/${airline.iata}.png"
                       alt="${airline.iata}"
                       loading="lazy"
                       onerror="this.style.display='none';this.parentElement.innerHTML='<span style=\\'font-size:0.6rem;font-weight:800;color:var(--teal-a)\\'>${airline.iata}</span>'">
                </div>
                <span class="bc-board-airline-name">${airline.name}</span>
              </div>` : ''}
            </div>
            <div class="bc-lug-icon-area">
              <div class="bc-lug-icon-wrap">
                <img src="img/luggage.png" alt="${tr('dash.board.luggage')}" class="bc-lug-img" loading="lazy">
              </div>
            </div>
          </div>
          <div class="bc-board-perf">
            <div class="bc-board-perf-dot"></div>
            <div class="bc-board-perf-dot"></div>
          </div>
          <div class="bc-board-baggage">${baggageRows}</div>`;
      })()}</div>

      <!-- PROGRESS -->
      <div class="bc bc-progress">
        <div class="bc-progress-label">${tr('dash.progress.label')}</div>
        <div class="bc-progress-inner">
          <div class="bc-progress-text">
            <div class="bc-progress-pct">${pct}%</div>
            <div class="bc-progress-sub">${totalSuggested > 0 ? tr('dash.progress.itemsSub', { packed: packedKeys.length, total: totalSuggested }) : tr('dash.progress.createTripToStart')}</div>
          </div>
          ${ring(pct, 72, 5)}
        </div>
        <div class="bc-progress-bar-track">
          <div class="bc-progress-bar-fill" style="width:${pct}%"></div>
        </div>
      </div>

      <!-- WEATHER -->
      <div class="bc bc-weather">
        ${hasTrip ? `
        <div class="bc-weather-top">
          <svg class="bc-weather-pin" width="11" height="11" viewBox="0 0 24 24" fill="currentColor"><path d="M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zm0 9.5c-1.38 0-2.5-1.12-2.5-2.5s1.12-2.5 2.5-2.5 2.5 1.12 2.5 2.5-1.12 2.5-2.5 2.5z"/></svg>
          <span class="bc-weather-place">${trip.destination.toUpperCase()}</span>
        </div>
        <div class="bc-weather-main">
          <div class="bc-weather-now">
            <div class="bc-weather-icon wx-idle" id="wIcon">⛅</div>
            <div class="bc-weather-now-text">
              <div class="bc-weather-temp" id="weatherTemp">—°F</div>
              <div class="bc-weather-cond" id="weatherCond">Loading…</div>
              <div class="bc-weather-feels" id="weatherFeels"></div>
            </div>
          </div>
          <div class="bc-weather-divider"></div>
          <div class="bc-weather-stats">
            <div class="bc-weather-stat">
              <span class="bc-weather-stat-label"><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 14.76V3.5a2 2 0 00-4 0v11.26a4 4 0 104 0z"/></svg>${tr('dash.weather.feelsLike')}</span>
              <span class="bc-weather-stat-val" id="statFeels">—</span>
            </div>
            <div class="bc-weather-stat">
              <span class="bc-weather-stat-label"><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2s6 7.2 6 11.5a6 6 0 11-12 0C6 9.2 12 2 12 2z"/></svg>${tr('dash.weather.humidity')}</span>
              <span class="bc-weather-stat-val" id="statHumidity">—</span>
            </div>
            <div class="bc-weather-stat">
              <span class="bc-weather-stat-label"><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 8h9a3 3 0 100-3M4 16h13a3 3 0 110 3M4 12h7"/></svg>${tr('dash.weather.wind')}</span>
              <span class="bc-weather-stat-val" id="statWind">—</span>
            </div>
          </div>
        </div>
        <div class="bc-weather-forecast" id="weatherForecast"></div>
        ` : `
        <div class="bc-weather-label">${tr('dash.weather.label')}</div>
        <div class="bc-weather-empty">
          <div class="bc-weather-icon wx-idle">☀️</div>
          <div class="bc-weather-cond">${tr('dash.weather.planTripFirst')}</div>
          <div class="bc-weather-city">${tr('dash.weather.noDestination')}</div>
        </div>
        `}
      </div>

      <!-- TRAVEL VIDEO CARD -->
      <div class="bc bc-tip bc-video-card" onclick="window.top.location.href='${nudgeLink}'" style="cursor:pointer;padding:0;background:#071e2a;">
        <video id="tipVideo" autoplay muted loop playsinline preload="none" style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover;z-index:0;opacity:0;transition:opacity 0.8s ease;border-radius:inherit;"></video>
        <div style="position:absolute;inset:0;z-index:1;background:linear-gradient(160deg,rgba(7,30,42,0.0) 0%,rgba(7,30,42,0.08) 100%);border-radius:inherit;pointer-events:none;"></div>
        <div style="position:relative;z-index:2;height:100%;display:flex;flex-direction:column;justify-content:flex-end;padding:20px 22px;">
          <div style="font-size:1rem;font-weight:700;color:#fff;line-height:1.25;text-shadow:0 1px 8px rgba(0,0,0,0.4);" id="nudgeTitle">${tr('dash.readyToStart')}</div>
          ${hasTrip ? `<div style="font-size:0.8rem;font-weight:600;color:rgba(255,255,255,0.8);margin-top:4px;text-shadow:0 1px 8px rgba(0,0,0,0.4);">${trip.destination}</div>` : ''}
        </div>
      </div>

      <!-- ACTIONS: intentionally never rendered here even when _isNativeOrAuthFlow
           reads false - see the delayed injection below, which only ever
           adds this card after confirming (twice, with a delay) that this
           truly is the public website. Rendering it immediately and
           removing it later (the old approach) meant any native/web
           mis-detection at initial render always flashed the web-only
           card first; defaulting to "not shown" instead means the worst
           case for a real web visitor is a brief delay, while native
           users can never see it at all, under any race condition. -->
    `;

    if (!_isNativeOrAuthFlow) {
      // A single delayed check (400ms, then 1.5s) still wasn't reliable
      // on a real device - Capacitor's bridge can apparently take
      // longer than that to attach, especially right after heavier
      // startup activity (e.g. landing here straight from a fresh
      // signup). Since there is no legitimate "web visitor" case inside
      // the compiled app at all, requiring several consecutive "not
      // native" readings spread across a few seconds - rather than one
      // single reading - makes a false positive (inserting this inside
      // the real app) vanishingly unlikely: the moment ANY check sees
      // native, insertion is permanently aborted for this page load.
      let _qaNotNativeStreak = 0;
      const QA_CONFIRMATIONS_NEEDED = 5; // 5 checks, 700ms apart = ~3.5s
      const _qaConfirmTimer = setInterval(() => {
        const isNativeNow = (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) || location.hash === '#pmAuthFlow' || window.innerWidth <= 640;
        if (isNativeNow) { clearInterval(_qaConfirmTimer); return; } // confirmed native or mobile-width - never insert
        if (++_qaNotNativeStreak < QA_CONFIRMATIONS_NEEDED) return; // keep waiting for more confirmations
        clearInterval(_qaConfirmTimer);
        const actionsHTML = `
      <div class="bc bc-actions" id="quickActionsCard">
        <div class="bc-actions-title">${tr('dash.quickActions.title')}</div>
        <button class="bc-action-btn" onclick="window.top.location.href='newTrip.html'">
          <svg class="bca-icon" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="16"/><line x1="8" y1="12" x2="16" y2="12"/></svg>
          <span class="bca-label">${tr('dash.newTrip')}</span><span class="bca-arrow">›</span>
        </button>
        <button class="bc-action-btn" onclick="window.top.location.href='packing-list.html'">
          <svg class="bca-icon" viewBox="0 0 24 24"><path d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2"/><rect x="9" y="3" width="6" height="4" rx="2"/><line x1="9" y1="12" x2="15" y2="12"/><line x1="9" y1="16" x2="13" y2="16"/></svg>
          <span class="bca-label">${tr('dash.quickActions.packingList')}</span><span class="bca-arrow">›</span>
        </button>
        <button class="bc-action-btn" onclick="window.top.location.href='${hasTrip ? 'tripPreview.html' : 'newTrip.html'}'">
          <svg class="bca-icon" viewBox="0 0 24 24"><path d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z"/><path d="M15 11a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
          <span class="bca-label">${hasTrip ? tr('dash.quickActions.tripDetails') : tr('dash.quickActions.planTrip')}</span><span class="bca-arrow">›</span>
        </button>
        <button class="bc-action-btn" onclick="window.top.location.href='discover.html'">
          <svg class="bca-icon" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><polygon points="16.24 7.76 14.12 14.12 7.76 16.24 9.88 9.88 16.24 7.76"/></svg>
          <span class="bca-label">${tr('nav.discover')}</span><span class="bca-arrow">›</span>
        </button>
        <button class="bc-action-btn" onclick="window.top.location.href='joinTrip.html'">
          <svg class="bca-icon" viewBox="0 0 24 24"><path d="M16 21v-2a4 4 0 00-4-4H6a4 4 0 00-4 4v2"/><circle cx="9" cy="7" r="4"/><line x1="19" y1="8" x2="19" y2="14"/><line x1="22" y1="11" x2="16" y2="11"/></svg>
          <span class="bca-label">${tr('dash.quickActions.joinTrip')}</span><span class="bca-arrow">›</span>
        </button>
      </div>`;
        bento.insertAdjacentHTML('beforeend', actionsHTML);
      }, 700);
    }

    /* ── Animate progress rings on every load ── */
    /* getBoundingClientRect forces a reflow so the browser commits the initial
       stroke-dashoffset before we add the transition and set the target value */
    setTimeout(() => {
      document.querySelectorAll('.ring-arc').forEach(arc => {
        arc.getBoundingClientRect();
        arc.style.transition = 'stroke-dashoffset 1.3s cubic-bezier(0.22,1,0.36,1)';
        arc.style.strokeDashoffset = arc.dataset.target;
      });
    }, 80);

    /* ── Hero interactions (only when trip exists) ── */
    if (hasTrip) {
      document.getElementById('heroCard').addEventListener('click', e => {
        if (!e.target.closest('#shareBtn')) window.top.location.href = 'tripPreview.html';
      });
      document.getElementById('shareBtn').addEventListener('click', e => {
        e.stopPropagation();
        // Was sharing plain text with no link — shareTrip() (used by the
        // trip cards further down) builds a real invite-code join link
        // for this trip, so reuse it here instead of a separate,
        // link-less implementation.
        shareTrip(trip.id);
      });
      const bg = document.getElementById('heroBg');
      document.getElementById('heroCard').addEventListener('mousemove', e => {
        const r = e.currentTarget.getBoundingClientRect();
        const x = (e.clientX - r.left) / r.width - 0.5;
        const y = (e.clientY - r.top) / r.height - 0.5;
        if (bg) bg.style.transform = `scale(1.06) translate(${x*14}px,${y*8}px)`;
      });
      document.getElementById('heroCard').addEventListener('mouseleave', () => {
        if (bg) bg.style.transform = 'scale(1)';
      });
      fetchWeather(trip.destination, trip.destinationLang, trip.fromDate, trip.toDate).then(w => {
        if (!w) { document.getElementById('weatherCond').textContent = tr('dash.weather.unavailable'); return; }
        const iconEl = document.getElementById('wIcon');
        iconEl.textContent = w.icon;
        iconEl.className = 'bc-weather-icon ' + wxAnimClass(w.code);
        document.getElementById('weatherTemp').textContent = formatTemp(w.temp);
        document.getElementById('weatherCond').textContent = WMO_LABEL_KEY[w.code] ? tr('dash.weather.cond.' + WMO_LABEL_KEY[w.code]) : tr('dash.weather.currentConditions');
        document.getElementById('weatherFeels').textContent = tr('dash.weather.feelsLikeValue', { temp: formatTemp(w.feelsLike) });
        document.getElementById('statFeels').textContent = formatTemp(w.feelsLike);
        document.getElementById('statHumidity').textContent = w.humidity + '%';
        document.getElementById('statWind').textContent = w.wind + ' mph';
        const forecastEl = document.getElementById('weatherForecast');
        if (forecastEl && w.days?.length) {
          forecastEl.innerHTML = w.days.map(d => `
            <div class="bc-weather-day${d.isToday ? ' bc-weather-day--today' : ''}">
              <div class="bc-weather-day-label">${d.label}</div>
              <div class="bc-weather-day-icon">${d.icon}</div>
              <div class="bc-weather-day-hi">${formatTemp(d.hi)}</div>
            </div>
          `).join('');
        }
      });
    }

    /* ── Trip card in grid ── */
    const tripsGrid = document.getElementById('tripsGrid');
    const allTrips  = JSON.parse(localStorage.getItem('pm_trips') || '[]');
    // Backfill legacy: if currentTrip isn't in pm_trips yet, add it
    if (trip && !allTrips.find(t => t.id === trip.id)) {
      allTrips.push(trip);
      localStorage.setItem('pm_trips', JSON.stringify(allTrips));
    }
    const isTripPast = t => t.toDate ? new Date(t.toDate + 'T23:59:59') < new Date() : false;
    if (allTrips.length > 0) {
      document.getElementById('tripsSection').style.display = '';
      const _myId = Auth.getSession()?.userId;
      // Newest-first within each group, but active/upcoming trips always
      // precede past ones — Array#sort is stable, so this partition alone
      // (without a secondary date comparator) keeps that reverse-chronological
      // order intact inside both groups.
      tripsGrid.innerHTML = allTrips.slice().reverse()
        .sort((a, b) => Number(isTripPast(a)) - Number(isTripPast(b)))
        .map(t => {
        const isActive = t.id === trip?.id;
        const tDays = t.fromDate ? daysTo(t.fromDate) : null;
        const isPast = isTripPast(t);
        const daysLabel = isPast ? tr('dash.tripCard.pastTripDays') : tDays === null ? '' : tDays > 0 ? tr('dash.tripCard.daysAway', { days: tDays }) : tDays === 0 ? tr('dash.tripCard.today') : tr('dash.tripCard.underway');
        const isOwnedByMe = !t._ownerId || t._ownerId === _myId;
        const deleteLabel = isOwnedByMe ? tr('dash.deleteLabel') : tr('dash.leaveLabel');
        return `
          <div class="trip-card${isActive ? ' trip-card--active' : ''}${isPast ? ' trip-card--past' : ''}" id="tc-${t.id}">
            <div class="trip-card-img" onclick="${isActive ? `window.top.location.href='tripPreview.html'` : `switchToTrip('${t.id}')`}" style="position:relative">
              <img src="${t.imageUrl || 'img/placeholderTrip.png'}" alt="${escapeHtml(t.destination || '')}" loading="lazy">
              ${isPast
                ? `<div class="trip-card-badge trip-card-badge--past">${tr('dash.pastTrip')}</div>`
                : isActive
                ? `<div class="trip-card-badge">${tr('dash.tripCard.active')}</div>`
                : `<div class="trip-card-badge trip-card-badge--switch">${tr('dash.tripCard.switch')}</div>`}
            </div>
            <div class="trip-card-body" onclick="${isActive ? `window.top.location.href='tripPreview.html'` : `switchToTrip('${t.id}')`}">
              <div class="trip-card-title">${escapeHtml(t.name || t.destination || '')}</div>
              <div class="trip-card-dates">${t.fromDate && t.toDate ? `${fmt(t.fromDate)} – ${fmt(t.toDate)}` : tr('dash.datesNotSet')}${daysLabel ? ` · <span style="color:${isPast ? '#e67e22' : 'var(--green-dark,#4d8225)'};font-weight:600">${daysLabel}</span>` : ''}</div>
              <div class="trip-card-footer">
                <div class="avatars" id="cardAvatars-${t.id}"></div>
                <div style="display:flex;align-items:center;gap:6px">
                  <button class="trip-card-share" onclick="event.stopPropagation();shareTrip('${t.id}')" title="${tr('dash.tripCard.sharePackingList')}">
                    <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/><line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/></svg>
                    ${tr('dash.share')}
                  </button>
                  <button class="trip-card-delete" onclick="event.stopPropagation();deleteTrip('${t.id}')" title="${deleteLabel}" aria-label="${deleteLabel}">
                    <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 01-2 2H8a2 2 0 01-2-2L5 6"/><path d="M10 11v6M14 11v6"/><path d="M9 6V4h6v2"/></svg>
                  </button>
                </div>
              </div>
            </div>
          </div>`;
      }).join('');
      allTrips.forEach(t => {
        const av = document.getElementById(`cardAvatars-${t.id}`);
        if (!av) return;
        for (let i = 0; i < Math.min(parseInt(t.travelers)||1, 5); i++) {
          const s = document.createElement('span');
          s.style.background = AVATAR_COLORS[i % AVATAR_COLORS.length];
          s.textContent = '✦'; s.style.fontSize = '0.45rem';
          av.appendChild(s);
        }
      });
    } else {
      document.getElementById('tripsSection').style.display = 'none';
    }

    /* ── Travel video card ── */
    (() => {
      const videoEl = document.getElementById('tipVideo');
      if (!videoEl) return;

      /* This card used to auto-fetch Pexels stock aerial footage, which
         unconditionally overrode whatever was playing - instantly for a
         returning visitor (cached rotation pool), or within a couple
         seconds for a first-time one (once the fetch resolved). That's
         why a real video set here never actually stayed visible.
         Replaced with a simple local-only rotation: one entry picked per
         page load, no network fetch, so nothing can silently swap it out
         mid-view. Add more filenames to VIDEO_QUEUE as they're supplied -
         everything else here already supports more than one. */
      // ?v=2 cache-busts these specific filenames: they were previously
      // served with an immutable, 1-year Cache-Control header while
      // encoded with an H.264 profile that silently broke inline
      // autoplay - any device that already fetched the old file under
      // this exact URL would never re-fetch the corrected one otherwise,
      // no matter how many times the file itself changed on the server.
      const VIDEO_QUEUE = [
        'img/hero-ready-to-start.mp4?v=2',
        'img/hero-desert-dunes.mp4',
        'img/hero-alpine-village.mp4',
        'img/hero-lake-dusk.mp4',
        'img/hero-palm-grove.mp4',
        'img/hero-colosseum-night.mp4',
        'img/hero-san-francisco.mp4',
        'img/hero-emerald-lake.mp4',
        'img/hero-budapest.mp4',
        'img/hero-cherry-blossom.mp4',
        'img/hero-speedboat-turquoise.mp4',
      ];
      const FALLBACK_VIDEO = 'img/hero-forest-compressed.mp4?v=2';

      ['pm_tip_video', 'pm_tip_videos'].forEach(k => localStorage.removeItem(k)); // old Pexels-pool keys

      function playVideo(url) {
        videoEl.src = url;
        videoEl.load();
        const tryPlay = () => videoEl.play().catch(() => {});
        tryPlay();
        videoEl.onloadeddata = () => { videoEl.style.opacity = '1'; tryPlay(); };
        videoEl.oncanplay   = () => { videoEl.style.opacity = '1'; tryPlay(); };
      }

      const idx = (parseInt(localStorage.getItem('pm_tip_idx') || '-1', 10) + 1) % VIDEO_QUEUE.length;
      localStorage.setItem('pm_tip_idx', idx);
      playVideo(VIDEO_QUEUE[idx]);
      videoEl.onerror = () => playVideo(FALLBACK_VIDEO);

      /* Diagnostic overlay confirmed play() genuinely rejects with
         NotAllowedError on this device - a real, explicit WebKit
         autoplay-policy block, not a loading/network/iframe issue, and
         not something the native WKWebViewConfiguration override
         (allowsInlineMediaPlayback / mediaTypesRequiringUserAction
         ForPlayback = []) is actually preventing in practice, for
         reasons that would need native-side device debugging to fully
         explain. Rather than keep chasing that configuration, satisfy
         the real requirement directly: WebKit always permits .play()
         once it's been called in direct response to a genuine user
         gesture. A capture-phase, document-wide, one-time listener on
         the very first touch/click anywhere in the app - not
         necessarily on the video itself - retries play() at that
         moment, which succeeds essentially immediately for any real
         user (they almost always tap something within the first
         second or two). Muted+loop are unaffected either way. */
      const _kickstartPlay = () => {
        document.removeEventListener('touchstart', _kickstartPlay, true);
        document.removeEventListener('mousedown', _kickstartPlay, true);
        if (videoEl.paused) videoEl.play().catch(() => {});
      };
      document.addEventListener('touchstart', _kickstartPlay, true);
      document.addEventListener('mousedown', _kickstartPlay, true);
    })();

    /* ── Micro-stats ── */
    (function () {
      const el = id => document.getElementById(id);
      if (el('statTrips')) el('statTrips').textContent = allTrips.length || 0;
      if (el('statPacked')) {
        const total = allTrips.reduce((s, t) =>
          s + Object.values(t.packItemState || {}).filter(v => v?.packed).length, 0);
        el('statPacked').textContent = total;
      }
      if (el('statDest')) el('statDest').textContent = new Set(allTrips.map(t => t.destination).filter(Boolean)).size;
    })();

    /* ── Destinations data + cache helpers (used by Inspired + Explore) ── */
    const DESTS = [
      {name:'Paris',     country:'France',     img:'img/paris.jpg',     fallback:'linear-gradient(135deg,#4a6fa5,#2c3e50)'},
      {name:'Bali',      country:'Indonesia',  img:'img/bali.jpg',      fallback:'linear-gradient(135deg,#e67e22,#c0392b)'},
      {name:'New York',  country:'USA',        img:'img/newyork.jpg',   fallback:'linear-gradient(135deg,#2c3e50,#3498db)'},
      {name:'Tokyo',     country:'Japan',      img:'img/tokyo.jpg',     fallback:'linear-gradient(135deg,#c0392b,#8e44ad)'},
      {name:'Cancun',    country:'Mexico',     img:'img/cancun.jpg',    fallback:'linear-gradient(135deg,#00b09b,#0099cc)'},
      {name:'Dubai',     country:'UAE',        img:'img/dubai.jpg',     fallback:'linear-gradient(135deg,#f7971e,#ffd200)'},
      {name:'Rome',      country:'Italy',      img:'img/rome.jpg',      fallback:'linear-gradient(135deg,#d35400,#e74c3c)'},
      {name:'Santorini', country:'Greece',     img:'img/santorini.jpg', fallback:'linear-gradient(135deg,#1a78c2,#00c6ff)'},
      {name:'Maldives',  country:'Maldives',   img:'img/maldives.jpg',  fallback:'linear-gradient(135deg,#00b4db,#0083b0)'},
      {name:'Banff',     country:'Canada',     img:'img/banff.jpg',     fallback:'linear-gradient(135deg,#2d6a4f,#1b4332)'},
      {name:'Barcelona', country:'Spain',      img:'img/barcelona.jpg', fallback:'linear-gradient(135deg,#f093fb,#c0392b)'},
      {name:'Sydney',    country:'Australia',  img:'img/sydney.jpg',    fallback:'linear-gradient(135deg,#4facfe,#00f2fe)'},
    ];
    const CACHE_TTL = 7 * 24 * 60 * 60 * 1000;
    function getDestCache(name) {
      try {
        const raw = localStorage.getItem('pm_dest_' + name);
        if (!raw) return null;
        const { url, ts } = JSON.parse(raw);
        if (Date.now() - ts > CACHE_TTL) { localStorage.removeItem('pm_dest_' + name); return null; }
        return url;
      } catch { return null; }
    }
    function setDestCache(name, url) {
      try { localStorage.setItem('pm_dest_' + name, JSON.stringify({ url, ts: Date.now() })); } catch {}
    }
    async function fetchDestPhoto(query) {
      try {
        const res  = await fetch(
          `/api/pexels?query=${encodeURIComponent(query)}&orientation=landscape&per_page=5`,
          { headers: { Authorization: `Bearer ${await Auth.getTokenAsync()}` } }
        );
        const data = await res.json();
        const photos = data.photos || [];
        if (!photos.length) return null;
        const pick = photos[Math.floor(Math.random() * photos.length)];
        return pick.src.medium || pick.src.large || null;
      } catch { return null; }
    }

    /* ── Others Also Packed ── */
    // [name, pct, circleBg, barColor]
    const POPULAR = {
      'Beach':           [['Sunscreen',90,'rgba(255,200,40,0.15)','#f5a623'],['Beach Towel',88,'rgba(30,150,220,0.14)','#29b6f6'],['Sunglasses',85,'rgba(255,200,40,0.12)','#f5a623'],['Flip Flops',82,'rgba(30,150,220,0.11)','#29b6f6'],['Snorkel Set',72,'rgba(30,200,200,0.12)','#26c6da']],
      'Hiking':          [['Hiking Boots',94,'rgba(95,157,48,0.15)','#7cc63e'],['Water Bottle',89,'rgba(95,157,48,0.12)','#7cc63e'],['Backpack',87,'rgba(95,157,48,0.10)','#7cc63e'],['Insect Repellent',75,'rgba(78,180,130,0.12)','#4ecece'],['Snacks',72,'rgba(220,150,50,0.12)','#f5a623']],
      'Camping':         [['Tent',95,'rgba(52,140,80,0.15)','#4caf50'],['Sleeping Bag',93,'rgba(52,140,80,0.13)','#4caf50'],['Camp Stove',80,'rgba(52,140,80,0.10)','#4caf50'],['Insect Repellent',77,'rgba(78,180,130,0.11)','#4ecece'],['Firestarter',70,'rgba(52,140,80,0.09)','#4caf50']],
      'Road Trip':       [['Snacks',91,'rgba(220,150,50,0.15)','#f5a623'],['Car Charger',88,'rgba(220,150,50,0.13)','#f5a623'],['Travel Pillow',82,'rgba(220,150,50,0.10)','#f5a623'],['Sunglasses',79,'rgba(255,200,40,0.11)','#f5a623'],['Water Bottle',76,'rgba(95,157,48,0.10)','#7cc63e']],
      'Snow Sports':     [['Ski Jacket',94,'rgba(100,160,220,0.15)','#42a5f5'],['Gloves',91,'rgba(100,160,220,0.13)','#42a5f5'],['Thermal Base Layer',88,'rgba(100,160,220,0.11)','#42a5f5'],['Ski Goggles',85,'rgba(100,160,220,0.09)','#42a5f5'],['Wool Socks',80,'rgba(95,157,48,0.12)','#7cc63e']],
      'Business Trip':   [['Laptop',96,'rgba(100,100,200,0.15)','#7986cb'],['Business Cards',85,'rgba(100,100,200,0.12)','#7986cb'],['Dress Shirts',84,'rgba(100,100,200,0.10)','#7986cb'],['Blazer',81,'rgba(100,100,200,0.09)','#7986cb'],['Notebook',76,'rgba(100,100,200,0.08)','#7986cb']],
      'City Sightseeing':[['Camera',89,'rgba(78,206,206,0.15)','#4ecece'],['Sneakers',87,'rgba(78,206,206,0.12)','#4ecece'],['Backpack',84,'rgba(95,157,48,0.11)','#7cc63e'],['Water Bottle',78,'rgba(95,157,48,0.09)','#7cc63e'],['Travel Guidebook',70,'rgba(78,206,206,0.09)','#4ecece']],
      'Swimming':        [['Goggles',92,'rgba(30,200,200,0.15)','#26c6da'],['Swim Cap',82,'rgba(30,200,200,0.12)','#26c6da'],['Aqua Shoes',75,'rgba(30,200,200,0.10)','#26c6da'],['Sunscreen',85,'rgba(255,200,40,0.12)','#f5a623'],['Flip Flops',78,'rgba(30,150,220,0.11)','#29b6f6']],
      'Gym':             [['Workout Clothes',91,'rgba(255,130,50,0.15)','#ff7043'],['Sports Shoes',88,'rgba(255,130,50,0.13)','#ff7043'],['Gym Towel',82,'rgba(255,130,50,0.11)','#ff7043'],['Water Bottle',79,'rgba(255,130,50,0.09)','#ff7043'],['Running Shoes',74,'rgba(255,130,50,0.08)','#ff7043']],
      'Night Out':       [['Blazer',88,'rgba(12,122,122,0.15)','#0c7a7a'],['Dress Shoes',84,'rgba(12,122,122,0.12)','#0c7a7a'],['Perfume/Cologne',80,'rgba(12,122,122,0.10)','#0c7a7a'],['Watch',75,'rgba(95,157,48,0.12)','#7cc63e'],['Jumpsuit',70,'rgba(12,122,122,0.09)','#0c7a7a']],
      'Festival':        [['Tent',89,'rgba(95,157,48,0.15)','#5f9d30'],['Sleeping Bag',86,'rgba(95,157,48,0.13)','#5f9d30'],['Sunglasses',83,'rgba(12,122,122,0.12)','#0c7a7a'],['Water Bottle',80,'rgba(95,157,48,0.10)','#7cc63e'],['Fanny Pack',76,'rgba(12,122,122,0.10)','#0c7a7a']],
      'Cruise':          [['Matching Set',90,'rgba(30,100,200,0.15)','#42a5f5'],['Motion Sickness Medication',85,'rgba(30,100,200,0.12)','#42a5f5'],['Panama Hat',82,'rgba(30,100,200,0.10)','#42a5f5'],['Waterproof Sandals',79,'rgba(30,100,200,0.09)','#42a5f5'],['Floral Top',74,'rgba(30,100,200,0.08)','#42a5f5']],
      'Dining':          [['Blazer',87,'rgba(180,80,80,0.15)','#ef5350'],['Dress Shoes',83,'rgba(180,80,80,0.12)','#ef5350'],['Button-Down Shirts',79,'rgba(180,80,80,0.10)','#ef5350'],['Dress Pants',74,'rgba(180,80,80,0.09)','#ef5350'],['Tie',70,'rgba(180,80,80,0.08)','#ef5350']],
      'Theme Park':      [['Sneakers',93,'rgba(220,100,50,0.15)','#ff7043'],['Water Bottle',89,'rgba(220,100,50,0.12)','#ff7043'],['Sunglasses',85,'rgba(220,100,50,0.10)','#ff7043'],['Power Bank',78,'rgba(100,100,200,0.10)','#7986cb'],['Camera',74,'rgba(78,206,206,0.10)','#4ecece']],
      'Baby':            [['Diapers',97,'rgba(78,206,206,0.15)','#4ecece'],['Baby Wipes',95,'rgba(78,206,206,0.13)','#4ecece'],['Baby Bottle',90,'rgba(95,157,48,0.13)','#7cc63e'],['Baby Clothes',87,'rgba(78,206,206,0.11)','#4ecece'],['Stroller',82,'rgba(95,157,48,0.10)','#7cc63e']],
      '_default':        [['Passport',97,'rgba(78,206,206,0.15)','#4ecece'],['Charger',95,'rgba(100,100,200,0.14)','#7986cb'],['Power Bank',90,'rgba(100,100,200,0.12)','#7986cb'],['Sneakers',85,'rgba(78,206,206,0.11)','#4ecece'],['Headphones',80,'rgba(100,100,200,0.10)','#7986cb']],
    };

    const activities = trip?.activityCategories?.length ? trip.activityCategories : ['_default'];
    const seen = new Set();
    const popularItems = [];
    activities.forEach(act => {
      (POPULAR[act] || POPULAR['_default']).forEach(item => {
        if (!seen.has(item[0])) { seen.add(item[0]); popularItems.push(item); }
      });
    });

    const shownItems = popularItems.slice(0, 5);
    const topPct = Math.max(...shownItems.map(([,pct]) => pct));
    document.getElementById('packedStrip').innerHTML = shownItems.map(([name, pct, circleBg, barColor]) => `
      <div class="packed-chip">
        <span class="packed-chip-pct">${pct}%</span>
        <div class="packed-chip-circle" style="background:${circleBg}">
          ${getItemIcon(name)}
        </div>
        ${pct === topPct ? `<div class="packed-top-pick">${tr('dash.popular.topPick')}</div>` : ''}
        <div class="packed-chip-name">${tItem(name)}</div>
        <div class="packed-chip-bar"><div class="packed-chip-fill" style="width:${pct}%;background:${barColor}"></div></div>
      </div>`).join('');

    /* ── Explore destinations with real photos ── */
    const strip = document.getElementById('exploreStrip');

    DESTS.forEach(d => {
      const c = document.createElement('div');
      c.className = 'explore-card';

      const imgSrc = d.img || getDestCache(d.name);
      const bgStyle = imgSrc
        ? `background:${d.fallback};background-image:url('${imgSrc}');background-size:cover;background-position:center`
        : `background:${d.fallback}`;

      c.innerHTML = `
        <div class="explore-card-bg" id="expbg-${d.name.replace(/\s+/g,'_')}" style="${bgStyle}"></div>
        <div class="explore-card-overlay"></div>
        <div class="explore-card-arrow"><svg viewBox="0 0 24 24"><line x1="5" y1="12" x2="19" y2="12"/><polyline points="12 5 19 12 12 19"/></svg></div>
        <div class="explore-card-label">${tTrendingDest(d.name)}</div>
        <div class="explore-card-country">${tTrendingDest(d.country)}</div>`;

      /* Pass the translated name through - newTrip.html's own geocoding
         is language-aware (see its fetchSuggestions/geocodeLookup), so
         e.g. "Нью-Йорк" resolves correctly in Ukrainian instead of
         needing the canonical English name (same as discover.html's
         Trending Destinations strip). */
      c.addEventListener('click', () => {
        localStorage.setItem('exploreDestination', tTrendingDest(d.name));
        window.top.location.href = 'newTrip.html';
      });
      strip.appendChild(c);
    });

    /* Fetch photos in background for any destinations without a local image */
    (async () => {
      for (const d of DESTS) {
        if (d.img || getDestCache(d.name)) continue;
        const url = await fetchDestPhoto(d.query||d.name);
        if (url) {
          setDestCache(d.name, url);
          const bgEl = document.getElementById('expbg-' + d.name.replace(/\s+/g,'_'));
          if (bgEl) {
            // Preload then fade in
            const img = new Image();
            img.onload = () => {
              bgEl.style.transition = 'background-image 0.4s ease';
              bgEl.style.backgroundImage = `url('${url}')`;
            };
            img.src = url;
          }
        }
        // Small delay between requests to avoid hammering the API
        await new Promise(r => setTimeout(r, 120));
      }
    })();

    /* ── Mark this user active (for the twice-a-week inactivity-nudge push) ──
       Throttled to once/hour locally so a person bouncing between tabs or
       reopening the app repeatedly doesn't spam profiles with writes -
       the cron only needs "roughly how recently", not exact precision. */
    (function () {
      const THROTTLE_MS = 60 * 60 * 1000;
      const last = parseInt(localStorage.getItem('pm_last_active_ping') || '0', 10);
      if (Date.now() - last < THROTTLE_MS) return;
      if (typeof DB === 'undefined' || !DB.pingActive) return;
      localStorage.setItem('pm_last_active_ping', String(Date.now()));
      DB.pingActive();
    })();

    /* ── Supabase background sync: pull latest trips, reload once if data differs ── */
    if (!sessionStorage.getItem('pm_synced')) {
      (async () => {
        const before = JSON.stringify((JSON.parse(localStorage.getItem('pm_trips') || '[]')).map(t => t.id + t.destination));
        const changed = await DB.syncTrips();
        if (!changed) return;
        const after = JSON.stringify((JSON.parse(localStorage.getItem('pm_trips') || '[]')).map(t => t.id + t.destination));
        if (before !== after) {
          sessionStorage.setItem('pm_synced', '1');
          location.reload();
        }
      })().catch(() => {});
    }

    /* ── Realtime: live cross-device sync via Supabase channel ── */
    (async () => {
      const sbClient = await window._pm_sbLoaded;
      if (!sbClient) return;
      const { data: { session } } = await sbClient.auth.getSession();
      if (!session) return;
      sbClient.channel('trips-realtime')
        .on('postgres_changes', {
          event: '*', schema: 'public', table: 'trips',
          filter: `user_id=eq.${session.user.id}`
        }, async () => {
          if (sessionStorage.getItem('pm_synced')) return;
          const changed = await DB.syncTrips();
          if (changed) { sessionStorage.setItem('pm_synced', '1'); location.reload(); }
        })
        .subscribe();
    })().catch(() => {});

    /* ── Service worker (offline support) ──
       Skipped inside the Capacitor iOS app: service workers behave inconsistently in
       Capacitor's WebView, and there's no meaningful extra "offline" benefit there
       beyond what Supabase/network already requires. */
    if ('serviceWorker' in navigator && !window.Capacitor) {
      navigator.serviceWorker.register('/service-worker.js').catch(() => {});
    }
