import SwiftUI
import UIKit

struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var tabRouter = TabRouter()
    @State private var language = LanguageManager.shared
    @State private var showLangSwitchSplash = false
    @State private var langSwitchCode: String?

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
                LoggedInGate()
                    .environment(tabRouter)
            }

            if showLangSwitchSplash, let code = langSwitchCode {
                LanguageSwitchSplash(code: code)
                    .transition(.opacity)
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
            WelcomeTourView(
                onCreateTrip: { appState.justSignedUp = false; tabRouter.selected = .newTrip },
                onExplore: { appState.justSignedUp = false; tabRouter.selected = .home }
            )
        } else {
            MainTabView()
        }
    }
}

/// Port of the Capacitor app's native splash screen
/// (ios-app/capacitor.config.json's `SplashScreen` plugin config:
/// backgroundColor #0d3347, a large green spinner, launchAutoHide false
/// so it stays up until the app is actually ready) — this app has no
/// Capacitor plugin to configure, so the same look is just a SwiftUI view
/// shown for exactly as long as AppState.route stays `.loading` (i.e.
/// until the initial Supabase session check resolves), rather than a
/// bare system ProgressView on a plain background.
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
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Brand.green)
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

    /// Which tabs have been opened at least once. A `switch` here tore the
    /// previous tab's view down and built the next one from scratch, which
    /// took its @State view model with it — so every single tab switch
    /// re-ran the screen's `.task` and showed its loading spinner again,
    /// even on a tab whose data was already fetched a second earlier.
    ///
    /// Each visited tab now stays mounted and is simply hidden, so going
    /// back to one is instant. Tracking visits (rather than mounting all
    /// five up front) keeps launch doing exactly the work it did before:
    /// only Home loads until another tab is actually opened.
    @State private var visited: Set<TabRouter.Tab> = [.home]

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                tab(.home) { HomeView() }
                tab(.discover) { DiscoverView() }
                tab(.newTrip) { NewTripTabView() }
                tab(.packing) { PackingTabView() }
                tab(.profile) { ProfileView() }
            }
            .onChange(of: tabRouter.selected, initial: true) { _, selected in
                visited.insert(selected)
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
        }
        .ignoresSafeArea(edges: .bottom)
    }

    /// Hidden rather than removed: opacity keeps the view in the hierarchy
    /// so its state survives, while hit-testing and accessibility are turned
    /// off so an invisible tab can't be tapped or read out.
    @ViewBuilder
    private func tab<Content: View>(_ which: TabRouter.Tab, @ViewBuilder content: () -> Content) -> some View {
        if visited.contains(which) {
            let isSelected = tabRouter.selected == which
            content()
                .opacity(isSelected ? 1 : 0)
                .allowsHitTesting(isSelected)
                .accessibilityHidden(!isSelected)
                .zIndex(isSelected ? 1 : 0)
        }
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
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                } else if let trip {
                    PackingListView(trip: trip)
                } else {
                    NoTripPackingEmptyState { tabRouter.selected = .newTrip }
                }
            }
            .task { await loadLastTrip() }
        }
    }

    private func loadLastTrip() async {
        isLoading = true
        defer { isLoading = false }
        guard let userId = try? await supabase.auth.session.user.id,
              let tripId = LastTripStore.get(userId: userId) else { return }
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
                    Text("No Trip Yet")
                        .font(.blauerNue(.heavy, size: 20))
                        .foregroundStyle(.white)
                    Text("Create a trip to get your weather-aware packing list.")
                        .font(.montserrat(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
                Button(action: onCreateTrip) {
                    Text("Create a Trip")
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
