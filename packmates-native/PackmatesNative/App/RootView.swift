import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var tabRouter = TabRouter()

    var body: some View {
        switch appState.route {
        case .loading:
            SplashView()
        case .loggedOut:
            WelcomeView()
        case .loggedIn:
            MainTabView()
                .environment(tabRouter)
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
        Brand.navyDeep.ignoresSafeArea()
            .overlay {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Brand.green)
                    .scaleEffect(1.6)
            }
    }
}

/// Matches lib/capacitor-nav.js's native-app-only bottom nav exactly:
/// Home / Discover / New Trip (raised center FAB) / Packing / Profile —
/// a custom bar, not a stock `TabView` (which can't do the raised-FAB
/// treatment). Notifications isn't a tab on the web app either — it's a
/// bell icon in the Home header (see HomeView), opened here as a sheet.
private struct MainTabView: View {
    @Environment(TabRouter.self) private var tabRouter

    var body: some View {
        ZStack(alignment: .bottom) {
            switch tabRouter.selected {
            case .home: HomeView()
            case .discover: DiscoverView()
            case .newTrip: NewTripTabView()
            case .packing: PackingTabView()
            case .profile: ProfileView()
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
                    .foregroundStyle(.white.opacity(0.55))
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
        .background(Brand.navyDeep)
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
