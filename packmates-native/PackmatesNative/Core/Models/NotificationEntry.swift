import Foundation

/// Mirrors notifications.js's `_ICONS` types.
enum NotificationType: String, Codable, Sendable {
    case packing, reminder, alert, trip, join, social, achievement, weather
}

/// Local, per-user, on-device-only — matches the web app exactly: there is
/// no Supabase `notifications` table, nothing syncs across devices.
/// `text` uses SwiftUI Markdown bold (`**like this**`) instead of the web
/// app's `<strong>` HTML, since `Text` renders Markdown natively.
struct NotificationEntry: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let dedupId: String
    let type: NotificationType
    let text: String
    let tripName: String?
    let time: Date
    var read: Bool

    init(type: NotificationType, text: String, tripName: String?, dedupId: String, time: Date = Date(), read: Bool = false) {
        self.id = UUID().uuidString
        self.dedupId = dedupId
        self.type = type
        self.text = text
        self.tripName = tripName
        self.time = time
        self.read = read
    }
}
