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
        Self.warnIfFirebaseBundleIdMismatched()
        Messaging.messaging().delegate = PushNotificationService.shared
        UNUserNotificationCenter.current().delegate = PushNotificationService.shared
        configureBrandAppearance()
        return true
    }

    /// Push silently does nothing when GoogleService-Info.plist belongs to
    /// a different bundle id than the app actually builds as: Firebase
    /// can't mint an FCM token, no row ever lands in `device_tokens`, and
    /// the only trace is one INFO line buried in the system log, which is
    /// how this went unnoticed. Says so in terms that name the fix.
    private static func warnIfFirebaseBundleIdMismatched() {
        guard let appId = Bundle.main.bundleIdentifier,
              let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let configId = plist["BUNDLE_ID"] as? String,
              configId != appId
        else { return }
        NSLog("[Packmates] PUSH IS DISABLED: GoogleService-Info.plist is for %@, this build is %@. Add an iOS app with bundle id %@ in the Firebase console, download its GoogleService-Info.plist, and replace packmates-native/PackmatesNative/GoogleService-Info.plist with it.", configId, appId, appId)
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
