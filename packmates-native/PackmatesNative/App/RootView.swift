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
            HomeView()
        }
    }
}
