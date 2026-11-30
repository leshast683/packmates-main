import SwiftUI

@main
struct PackmatesNativeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(\.font, .custom("Montserrat-Regular", size: 17, relativeTo: .body))
                .task {
                    appState.start()
                }
        }
    }
}
