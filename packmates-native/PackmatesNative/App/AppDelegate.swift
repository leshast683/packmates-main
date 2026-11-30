import UIKit
import FirebaseCore
import FirebaseMessaging

/// Only exists because APNs registration callbacks
/// (`didRegisterForRemoteNotificationsWithDeviceToken`) require
/// `UIApplicationDelegate`, which a pure SwiftUI `App` lifecycle doesn't
/// expose directly — wired in via `@UIApplicationDelegateAdaptor`.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        Messaging.messaging().delegate = PushNotificationService.shared
        UNUserNotificationCenter.current().delegate = PushNotificationService.shared
        configureBrandAppearance()
        return true
    }

    /// Navigation/tab bar chrome is UIKit under the hood even in a pure
    /// SwiftUI app, so it doesn't pick up SwiftUI's `.font()` environment —
    /// set it here instead, once, at launch. Per-screen SwiftUI `.font()`
    /// calls elsewhere are untouched.
    private func configureBrandAppearance() {
        UINavigationBar.appearance().titleTextAttributes = [.font: UIFont.montserrat(.bold, size: 17)]
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: UIFont.montserrat(.bold, size: 34)]

        let tabItemAppearance = UITabBarItemAppearance()
        tabItemAppearance.normal.titleTextAttributes = [.font: UIFont.montserrat(size: 11)]
        tabItemAppearance.selected.titleTextAttributes = [.font: UIFont.montserrat(.medium, size: 11)]
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.stackedLayoutAppearance = tabItemAppearance
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }
}
