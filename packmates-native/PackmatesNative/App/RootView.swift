import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            switch appState.route {
            case .loading:
                ProgressView()
            case .loggedOut:
                Text("Logged out — Welcome/Login screens land in Phase 1")
                    .multilineTextAlignment(.center)
                    .padding()
            case .loggedIn:
                Text("Logged in — Home screen lands in Phase 2")
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
    }
}
