import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.route {
        case .loading:
            ProgressView()
        case .loggedOut:
            WelcomeView()
        case .loggedIn:
            MainTabView()
        }
    }
}

private struct MainTabView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Trips", systemImage: "suitcase.fill") }
            DiscoverView()
                .tabItem { Label("Discover", systemImage: "safari.fill") }
            NotificationsView()
                .tabItem { Label("Notifications", systemImage: "bell.fill") }
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.fill") }
        }
    }
}
