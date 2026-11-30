import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState
    @State private var tabRouter = TabRouter()

    var body: some View {
        switch appState.route {
        case .loading:
            ProgressView()
        case .loggedOut:
            WelcomeView()
        case .loggedIn:
            MainTabView()
                .environment(tabRouter)
        }
    }
}

/// Matches index.html's real bottom-nav exactly: Home / Discover /
/// Packing / New Trip / Profile. Notifications isn't a tab on the web
/// app either — it's a bell icon in the Home header (see HomeView),
/// opened here as a sheet.
private struct MainTabView: View {
    @Environment(TabRouter.self) private var tabRouter

    var body: some View {
        @Bindable var router = tabRouter
        TabView(selection: $router.selected) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(TabRouter.Tab.home)
            DiscoverView()
                .tabItem { Label("Discover", systemImage: "safari.fill") }
                .tag(TabRouter.Tab.discover)
            PackingTabView()
                .tabItem { Label("Packing", systemImage: "checklist") }
                .tag(TabRouter.Tab.packing)
            NewTripTabView()
                .tabItem { Label("New Trip", systemImage: "plus.circle.fill") }
                .tag(TabRouter.Tab.newTrip)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.fill") }
                .tag(TabRouter.Tab.profile)
        }
    }
}

/// Port of packing-list.html's direct-nav behavior: tapping "Packing" in
/// the bottom nav resumes whichever trip was last opened (`currentTrip`
/// on web, `LastTripStore` here) rather than requiring a trip be picked
/// again.
private struct PackingTabView: View {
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
                    ContentUnavailableView("No trip selected", systemImage: "checklist", description: Text("Open a trip from Home to start packing."))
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
