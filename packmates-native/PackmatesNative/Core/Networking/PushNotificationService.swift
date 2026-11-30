import UIKit
import FirebaseMessaging
import Observation

/// Port of lib/push-notifications.js's registration + tap-to-navigate flow.
/// Must be an `NSObject` subclass (not an actor) because `MessagingDelegate`
/// and `UNUserNotificationCenterDelegate` are Objective-C protocols assigned
/// as `weak` delegates — actors can't satisfy that.
@MainActor
@Observable
final class PushNotificationService: NSObject, MessagingDelegate, UNUserNotificationCenterDelegate {
    static let shared = PushNotificationService()

    /// Set when a notification is tapped while the app is backgrounded/killed,
    /// matching `notificationActionPerformed`'s "open the relevant trip" behavior.
    /// A view observes this and navigates, then clears it.
    private(set) var pendingTripId: String?

    func clearPendingNavigation() {
        pendingTripId = nil
    }

    /// Call after login (or at launch if already logged in) — requests
    /// permission and, once granted, triggers APNs registration, which in
    /// turn causes Firebase to hand back an FCM token via the delegate
    /// callback below.
    func requestAuthorizationAndRegister() async {
        let center = UNUserNotificationCenter.current()
        let granted = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        guard granted == true else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task {
            guard let userId = try? await supabase.auth.session.user.id else { return }
            try? await DeviceTokenRepository().register(token: fcmToken, userId: userId)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let tripId = response.notification.request.content.userInfo["tripId"] as? String
        Task { @MainActor in
            pendingTripId = tripId
        }
        completionHandler()
    }
}
