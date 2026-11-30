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
            LoggedInPlaceholderView()
        }
    }
}

private struct LoggedInPlaceholderView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 16) {
            Text("Logged in — Home screen lands in Phase 2")
                .multilineTextAlignment(.center)
            Button("Sign Out") {
                Task { await appState.signOut() }
            }
        }
        .padding()
    }
}
