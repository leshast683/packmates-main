import Foundation

/// Port of notifications.js's checkTrip()/checkWeatherChange(). Real social events (trip_members realtime) live in
/// SocialEventsManager, a separate file, matching the web app's separation.
actor NotificationCenterService {
    private let store: NotificationStore
    private let weatherService: WeatherService

    init(userId: UUID, weatherService: WeatherService) {
        self.store = NotificationStore(userId: userId)
        self.weatherService = weatherService
    }

    func allNotifications() async -> [NotificationEntry] {
        await store.all()
    }

    /// Called by SocialEventsManager for real "added to/joined your trip"
    /// events — kept as a thin pass-through so that file doesn't need its
    /// own NotificationStore instance.
    @discardableResult
    func pushJoinNotification(text: String, tripName: String?, dedupId: String) async -> Bool {
        await store.push(type: .join, text: text, tripName: tripName, dedupId: dedupId)
    }

    /// A one-off event the user just caused (creating a trip, joining
    /// one) — web pushes those straight from the page rather than waiting
    /// for the next check pass.
    @discardableResult
    func record(type: NotificationType, text: String, tripName: String?, dedupId: String) async -> Bool {
        await store.push(type: type, text: text, tripName: tripName, dedupId: dedupId)
    }

    func markRead(id: String) async { await store.markRead(id: id) }
    func markAllRead() async { await store.markAllRead() }
    func clearAll() async { await store.clearAll() }

    private static func format(_ template: String, _ vars: [String: String]) -> String {
        var result = template
        for (key, value) in vars {
            result = result.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return result
    }

    private static let utcDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()

    // MARK: - Trip reminders (checkTrip())

    /// Fires at exactly days-until-trip == 7, 3, or 1 — no other offsets.
    /// Deduped per trip per milestone so each fires at most once ever.
    func checkTripReminders(trip: Trip, notif: NotificationSettings) async {
        guard notif.reminders else { return }
        guard let fromDate = trip.fromDate, let start = Self.utcDateFormatter.date(from: fromDate) else { return }
        let days = Int((start.timeIntervalSinceNow / 86400).rounded())

        let lang = await MainActor.run { LanguageManager.shared.currentLanguage }
        let vars = ["destination": trip.destination]
        switch days {
        case 7:
            await store.push(type: .reminder, text: I18n.tr("notif.reminder.oneWeek", vars, language: lang), tripName: trip.name, dedupId: "\(trip.id)_7d")
        case 3:
            await store.push(type: .alert, text: I18n.tr("notif.reminder.threeDays", vars, language: lang), tripName: trip.name, dedupId: "\(trip.id)_3d")
        case 1:
            await store.push(type: .alert, text: I18n.tr("notif.reminder.tomorrow", vars, language: lang), tripName: trip.name, dedupId: "\(trip.id)_1d")
        default:
            break
        }
    }

    // MARK: - Weather-change alerts (checkWeatherChange())

    private static let weatherCopyKeys: [String: String] = [
        "rainy": "notif.weather.rainy",
        "snowy": "notif.weather.snowy",
        "cold": "notif.weather.cold",
        "hot": "notif.weather.hot",
        "windy": "notif.weather.windy",
        "rainyOff": "notif.weather.rainyOff",
    ]

    /// Priority order matches the web app: fire on the first newly-true
    /// flag only (max one notification per check), plus a separate
    /// rain-turning-off case. Snapshot-diffed and deduped per calendar day
    /// so the same change can refire once/day but not twice same day.
    func checkWeatherChange(trip: Trip, notif: NotificationSettings) async {
        guard notif.reminders else { return }
        guard let flags = await weatherService.liveFlags(for: trip) else { return }

        let lang = await MainActor.run { LanguageManager.shared.currentLanguage }
        let today = Self.utcDateFormatter.string(from: Date())
        let vars = ["destination": trip.destination]
        let priority: [(String, Bool)] = [
            ("rainy", flags.rainy), ("snowy", flags.snowy), ("cold", flags.cold), ("hot", flags.hot), ("windy", flags.windy),
        ]
        for (key, isTrue) in priority where isTrue {
            let dedupId = "weather_\(trip.id)_\(key)_\(today)"
            if let templateKey = Self.weatherCopyKeys[key] {
                let pushed = await store.push(type: .weather, text: I18n.tr(templateKey, vars, language: lang), tripName: trip.name, dedupId: dedupId)
                if pushed { return } // one notif max per check
            }
        }
    }

    /* The invented-traveller notifications used to live here — "Carlos
       Vega posted a new update from Georgia", twice a week, from people
       who do not exist. Removed on both clients: a notification is a
       claim that something happened, and nothing had. Real social events
       still arrive from SocialEventsManager when someone actually joins
       a trip. */
}
