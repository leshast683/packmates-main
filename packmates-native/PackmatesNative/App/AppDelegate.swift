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
        return true
    }
}
