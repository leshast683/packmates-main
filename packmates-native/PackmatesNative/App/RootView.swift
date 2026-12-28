import SwiftUI
import UIKit

struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var tabRouter = TabRouter()
    @State private var language = LanguageManager.shared
    @State private var showLangSwitchSplash = false
    @State private var langSwitchCode: String?
    /// Covers the UI for the snapshot iOS takes for the app switcher.
    @State private var privacyShade = false
    /// An invite code from a packmatesai.com/joinTrip.html link. Held
    /// rather than acted on, because the link can arrive while the app is
    /// still on the splash or the person isn't signed in yet — in which
    /// case it waits for them instead of being dropped.
    @State private var pendingInviteCode: String?
    /// The tier to celebrate, if one was just reached.
    @State private var celebratingTier: BadgeTier?

    var body: some View {
        // Base layer behind every branch below, so the very first frame of
        // a fresh NavigationStack/TabView (before ITS OWN background
        // modifier has actually painted) never shows the system's default
        // white for even one frame during a route transition.
        ZStack {
            Brand.bg.ignoresSafeArea()

            switch appState.route {
            case .loading:
                SplashView()
            case .loggedOut:
                WelcomeView()
            case .loggedIn:
                /* The splash stays up over the signed-in UI until it has
                   something to show, rather than coming down the moment
                   the session check resolves and leaving Home to put up a
                   second loading screen. One wait, one splash. */
                ZStack {
                    LoggedInGate()
                        .environment(tabRouter)
                    if !appState.initialContentReady {
                        SplashView()
                            .transition(.opacity)
                            .zIndex(1)
                    }
                }
                .animation(.easeOut(duration: 0.25), value: appState.initialContentReady)
                /* Failsafe: nothing should be able to strand the user on a
                   splash. If the first load hangs — no network, a wedged
                   request — this lets the UI through anyway, and Home
                   shows its own empty or loading state from there. */
                .task {
                    try? await Task.sleep(for: .seconds(6))
                    appState.initialContentReady = true
                }
            }

            if showLangSwitchSplash, let code = langSwitchCode {
                LanguageSwitchSplash(code: code)
                    .transition(.opacity)
            }

            /* iOS photographs the screen when the app goes to the
               background and shows that image in the app switcher, in
               Spotlight, and to whoever picks the phone up next. For this
               app that picture is somebody's trips, their packing list and
               their profile. The brand splash stands in for it.

               Keyed to didEnterBackground rather than scenePhase on
               purpose: a permission dialog or a share sheet makes the
               scene merely *inactive*, and shading on that would flash
               this over the UI every time one appeared, while the app
               switcher snapshot is taken only after backgrounding. */
            /* Above every tab and the tab bar, below the privacy shade —
               a celebration should never be the thing left on screen in
               the app switcher. */
            if let tier = celebratingTier {
                LevelUpCelebration(tier: tier) { celebratingTier = nil }
                    .zIndex(50)
            }

            if privacyShade {
                SplashView()
                    .transition(.identity)
                    .zIndex(99)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .badgeLevelDidAdvance)) { note in
            guard let tier = note.object as? BadgeTier else { return }
            celebratingTier = tier
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            privacyShade = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            privacyShade = false
        }
        /* The site has served an apple-app-site-association naming this
           app and /joinTrip.html* since the Capacitor build, so these
           links were always eligible to open here; nothing in the app had
           ever looked at one. An unrecognised link returns nil from
           InviteLink and falls through to the system, which opens the web
           page exactly as before. */
        .onOpenURL { url in
            guard let code = InviteLink.inviteCode(from: url) else { return }
            pendingInviteCode = code
        }
        .sheet(isPresented: .init(
            get: { pendingInviteCode != nil && appState.route == .loggedIn },
            set: { if !$0 { pendingInviteCode = nil } }
        )) {
            if let code = pendingInviteCode {
                JoinTripSheet(inviteCode: code) { _ in
                    pendingInviteCode = nil
                    NotificationCenter.default.post(name: .tripsDidChange, object: nil)
                    tabRouter.select(.home)
                }
            }
        }
        .onChange(of: language.switchAnimationLanguage) { _, newValue in
            guard let code = newValue else { return }
            langSwitchCode = code
            withAnimation(.easeOut(duration: 0.4)) { showLangSwitchSplash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation(.easeOut(duration: 0.4)) { showLangSwitchSplash = false }
                language.switchAnimationLanguage = nil
            }
        }
        /* The app is light-only and always has been: Brand has no dark
           variants — bg is a fixed #eef1f5, surface is white, the text
           colours are fixed navy. On a phone in dark mode that is not a
           theme, it is a bug, and it showed up everywhere a view let the
           system paint behind it: Discover went black under navy
           headings, the Packing tab's spinner sat on a black screen, and
           all nine sheets in the app turned dark grey while their text
           stayed navy.

           Pinning the scene to light fixes the class rather than the nine
           instances, and keeps fixing it for screens nobody has written
           yet. The deliberate `.environment(\.colorScheme, .dark)` calls
           — frosted glass over dark artwork — are local overrides and are
           unaffected.

           Supporting dark mode properly means giving every Brand colour a
           dark variant. That is a design decision, not a bug fix. */
        .preferredColorScheme(.light)
    }
}

/// Port of lib/i18n.js's showLangSwitchSplash() - a full-screen white
/// overlay with the selected language's badge image, scaling/fading in,
/// holding briefly, then fading out.
private struct LanguageSwitchSplash: View {
    let code: String

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            if let uiImage = SplashView.bundledImage("lang_\(code)") {
                Image(uiImage: uiImage)
                    .resizable().scaledToFit()
                    .frame(width: 220, height: 220)
            }
        }
    }
}

/// Gates the first screen a signed-in person sees on AppState.justSignedUp
/// - matches web's signup.html, which redirects straight to
/// welcomeTour.html right after registration, rather than checking
/// profile.tourSeen on every future login. Only ever true for the signup
/// that just happened in THIS app session, so a returning user (even one
/// whose tourSeen happens to be false) never sees the tour again.
private struct LoggedInGate: View {
    @Environment(AppState.self) private var appState
    @Environment(TabRouter.self) private var tabRouter

    var body: some View {
        if appState.justSignedUp {
            /* The tour replaces Home entirely, so nothing else would ever
               flip this and the splash would sit on top of the tour. */
            WelcomeTourView(
                onCreateTrip: { appState.justSignedUp = false; tabRouter.selected = .newTrip },
                onExplore: { appState.justSignedUp = false; tabRouter.selected = .home }
            )
            .onAppear { appState.initialContentReady = true }
        } else {
            MainTabView()
        }
    }
}

/// The whole loading state, and the only one: a single still image shown
/// for exactly as long as AppState.route stays `.loading` (i.e. until the
/// initial Supabase session check resolves).
///
/// There used to be three things here — a solid-colour launch storyboard,
/// then this photo with the word "Loading" baked into it, then a spinner
/// drawn on top of that word. Three loading affordances for one wait. The
/// storyboard now shows this same image, the word is painted out of the
/// art, and the spinner is gone, so launch is one picture that simply
/// stops being there. Matches the mobile web app, which has one splash
/// and no separate loading step either side of it.
private struct SplashView: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let uiImage = Self.bundledImage("splash_bg") {
                    Image(uiImage: uiImage)
                        .resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    Brand.navyDeep
                }

                // Sits just under the "Loading" text baked into splash_bg.jpg
                // (both the app icon and that word are part of the image
                // itself, not drawn separately here) - this fraction matches
                // where that text falls in the source art.
                SplashSpinner()
                    .frame(width: SplashSpinner.diameter, height: SplashSpinner.diameter)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.465)

            }
        }
        .ignoresSafeArea()
        .background(Brand.navyDeep)
    }

    fileprivate static var imageCache: [String: UIImage] = [:]

    fileprivate static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        for ext in ["png", "jpg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                imageCache[name] = image
                return image
            }
        }
        return nil
    }
}

/// Matches lib/capacitor-nav.js's native-app-only bottom nav exactly:
/// Home / Discover / New Trip (raised center FAB) / Packing / Profile —
/// a custom bar, not a stock `TabView` (which can't do the raised-FAB
/// treatment). Notifications isn't a tab on the web app either — it's a
/// bell icon in the Home header (see HomeView), opened here as a sheet.
private struct MainTabView: View {
    @Environment(TabRouter.self) private var tabRouter
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @State private var didRunLaunchChecks = false
    @State private var push = PushNotificationService.shared
    /// The notification currently being toasted, and the work item that
    /// takes it away again.
    @State private var toastEntry: NotificationEntry?
    @State private var toastDismissal: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                tab(.home) { HomeView() }
                tab(.discover) { DiscoverView() }
                tab(.newTrip) { NewTripTabView() }
                tab(.packing) { PackingTabView() }
                tab(.profile) { ProfileView() }
            }

            // Frosted glass that fades in from fully transparent to fully
            // blurred, so content scrolling behind the tab bar eases into
            // it instead of being cut off sharply or just darkened.
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .frame(height: 130)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .mask(
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 130)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                )
                .allowsHitTesting(false)

            CustomTabBar()

            if let toastEntry {
                NotificationToast(
                    entry: toastEntry,
                    onTap: {
                        dismissToast()
                        tabRouter.select(.home)
                        showNotifications = true
                    },
                    onDismiss: dismissToast
                )
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(2)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: toastEntry)
        /* notifications.js runs its whole check pass on every page load.
           Launch and return-to-foreground are this app's equivalent — the
           pass used to live in the Notifications sheet's own `.task`, so a
           trip reminder only came into being once you went looking for it. */
        .task { await runLaunchChecksIfReady() }
        /* Held until the splash is down. The pass takes a few seconds of
           network, so firing it at mount meant the toast came and went
           behind the splash image and the first thing you ever saw of a
           new notification was a row in the bell. */
        .onChange(of: appState.initialContentReady) { _, _ in
            Task { await runLaunchChecksIfReady() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await NotificationChecks.shared.run() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .inAppNotificationDidArrive)) { note in
            guard let entry = note.object as? NotificationEntry else { return }
            showToast(entry)
        }
        /* A push tapped while the app was backgrounded or closed. Web's
           notificationActionPerformed sends you to the dashboard; if the
           payload named a trip, open that trip rather than just the tab. */
        .onChange(of: push.pendingTripId) { _, tripId in
            guard let tripId else { return }
            tabRouter.select(.home)
            tabRouter.homePath.append(HomeRoute.tripOverview(tripId))
            push.clearPendingNavigation()
        }
        .sheet(isPresented: $showNotifications) { NotificationsView() }
    }

    @State private var showNotifications = false

    private func runLaunchChecksIfReady() async {
        guard appState.initialContentReady, !didRunLaunchChecks else { return }
        didRunLaunchChecks = true
        await NotificationChecks.shared.run(force: true)
    }

    private func showToast(_ entry: NotificationEntry) {
        toastDismissal?.cancel()
        toastEntry = entry
        toastDismissal = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            toastEntry = nil
        }
    }

    private func dismissToast() {
        toastDismissal?.cancel()
        toastEntry = nil
    }

    /// Every tab is mounted from launch and merely hidden, never removed.
    ///
    /// This started as a `switch`, which tore the previous tab's view down
    /// and built the next one fresh — taking its @State view model with it,
    /// so each switch re-ran the screen's `.task` and showed its spinner
    /// again. Keeping only *visited* tabs alive fixed going back to a tab
    /// but not going to one the first time, which is most of the spinners a
    /// user actually sees.
    ///
    /// Mounted-but-hidden still runs `.task`, so every tab fetches during
    /// the splash hold instead of when it's tapped, and all of them are
    /// warm by the time the app is interactive.
    ///
    /// Hit-testing and accessibility are off for hidden tabs so an
    /// invisible one can't be tapped or read out.
    private func tab<Content: View>(_ which: TabRouter.Tab, @ViewBuilder content: () -> Content) -> some View {
        let isSelected = tabRouter.selected == which
        return content()
            .opacity(isSelected ? 1 : 0)
            .allowsHitTesting(isSelected)
            .accessibilityHidden(!isSelected)
            .zIndex(isSelected ? 1 : 0)
    }
}

/// Port of packing-list.html's direct-nav behavior: tapping "Packing" in
/// the bottom nav resumes whichever trip was last opened (`currentTrip`
/// on web, `LastTripStore` here) rather than requiring a trip be picked
/// again.
private struct PackingTabView: View {
    @Environment(TabRouter.self) private var tabRouter
    @State private var trip: Trip?
    @State private var isLoading = true

    var body: some View {
        @Bindable var tabRouter = tabRouter
        return NavigationStack(path: $tabRouter.packingPath) {
            Group {
                if isLoading {
                    ProgressView().tint(Brand.green)
                } else if let trip {
                    PackingListView(trip: trip)
                } else {
                    NoTripPackingEmptyState { tabRouter.selected = .newTrip }
                }
            }
            /* A NavigationStack with no background of its own falls
               through to the system's, which is black in dark mode — so
               resuming the last trip showed a black screen with a bare
               spinner on it for as long as the fetch took. The palette
               has no dark variants, so every screen paints its own. */
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.bg)
            .task { await loadLastTrip() }
            .onReceive(NotificationCenter.default.publisher(for: .tripsDidChange)) { _ in
                Task { await loadLastTrip(showSpinner: false) }
            }
        }
    }

    private func loadLastTrip(showSpinner: Bool = true) async {
        if showSpinner { isLoading = true }
        defer { isLoading = false }
        guard let userId = try? await supabase.auth.session.user.id,
              let tripId = LastTripStore.get(userId: userId) else {
            // No saved trip any more (the one that was there was just
            // deleted) — fall back to the empty state rather than keeping
            // a screen for a trip that no longer exists.
            trip = nil
            return
        }
        trip = try? await TripRepository().fetchTrips().first { $0.id == tripId }?.trip
    }
}

/// Branded replacement for a bare ContentUnavailableView - matches
/// HeroCardView's own "no trip yet" state on Home (same icon/headline/
/// button treatment) instead of a plain system icon + text, with a real
/// tappable button that routes to New Trip rather than just telling the
/// user to go find one themselves.
private struct NoTripPackingEmptyState: View {
    let onCreateTrip: () -> Void
    @State private var language = LanguageManager.shared

    var body: some View {
        ZStack {
            if let uiImage = Self.bundledImage("packing_empty_bg") {
                Image(uiImage: uiImage)
                    .resizable().scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
            } else {
                Brand.navyDeep.ignoresSafeArea()
            }

            VStack(spacing: 16) {
                Image("LaunchIcon")
                    .resizable().scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(radius: 8)
                VStack(spacing: 6) {
                    Text(language.tr("app.noTrip.title"))
                        .font(.blauerNue(.heavy, size: 20))
                        .foregroundStyle(.white)
                    Text(language.tr("app.noTrip.subtitle"))
                        .font(.montserrat(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
                Button(action: onCreateTrip) {
                    Text(language.tr("app.noTrip.cta"))
                        .font(.montserrat(.bold, size: 13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 11)
                        .background(Brand.green, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(32)
        }
    }

    private static var imageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        for ext in ["png", "jpg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                imageCache[name] = image
                return image
            }
        }
        return nil
    }
}

/// Resets NewTripView each time the tab is selected (a `New Trip` tab
/// should always start from a blank form, not keep showing whatever was
/// typed last time) and returns to Home once a trip is created.
private struct NewTripTabView: View {
    @Environment(TabRouter.self) private var tabRouter
    @State private var instanceId = UUID()

    var body: some View {
        NavigationStack {
            NewTripView(onTripCreated: {
                tabRouter.selected = .home
                instanceId = UUID()
            })
            .id(instanceId)
        }
    }
}

/// The splash's spinner, drawn to match the static arc baked into the
/// launch artwork exactly — same diameter, stroke, colour and sweep.
///
/// It used to be a stock `ProgressView(.circular)`, which iOS draws as
/// eight fading spokes. The launch storyboard can't animate, so it shows
/// a still arc, and the moment SwiftUI took over the shape changed from
/// an arc to spokes mid-spin — a visible swap in the middle of loading.
/// Same shape on both sides now, so all that happens at handover is that
/// it starts turning.
///
/// Driven by TimelineView rather than a `.repeatForever` animation
/// started in `onAppear`: that kind of animation is silently dropped when
/// the view's body rebuilds, leaving a frozen spinner. A date-derived
/// angle can't stall.
struct SplashSpinner: View {
    /// 20pt across, matching the arc baked into splash_bg.png (which is
    /// sized as 20/852 of the artwork's height).
    static let diameter: CGFloat = 20
    private static let sweep: CGFloat = 290 / 360   // PIL arc: -90° to 200°
    private static let secondsPerTurn: Double = 0.9

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = (t.truncatingRemainder(dividingBy: Self.secondsPerTurn) / Self.secondsPerTurn) * 360
            Circle()
                .trim(from: 0, to: Self.sweep)
                .stroke(Brand.green, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                // SwiftUI trims from 3 o'clock; the baked arc starts at 12.
                .rotationEffect(.degrees(-90 + angle))
        }
    }
}
