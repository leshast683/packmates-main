import Foundation
import Supabase

/// The notification check pass, owned by the app rather than by the
/// Notifications screen.
///
/// notifications.js is a global script: `init()` runs trip reminders, the
/// weather check, the bot roll and the social-event catch-up on EVERY page
/// load, whether or not you ever open the bell. Here that pass lived in
/// `NotificationsView.task`, so a trip reminder or a weather alert only
/// came into existence at the moment you opened the sheet to look for it —
/// and nothing could ever toast, because nothing was ever produced while
/// you were on another screen.
///
/// Running from the app shell instead makes "launch" and "return to
/// foreground" the native equivalent of web's page load. Every check
/// dedups on its own `dedupId`, so running more often can't duplicate
/// anything; the interval below only exists to keep app-switching from
/// firing a burst of network calls.
@MainActor
@Observable
final class NotificationChecks {
    static let shared = NotificationChecks()

    /// The one service instance for this session. Shared because the store
    /// underneath is a single JSON file per user — two services would be
    /// two actors writing the same file.
    private(set) var service: NotificationCenterService?

    private var userId: UUID?
    private var lastRun: Date?
    private var socialEventsStarted = false
    private var running = false
    private let socialEvents = SocialEventsManager()
    private let minimumInterval: TimeInterval = 30

    private init() {}

    func run(force: Bool = false) async {
        guard !running else { return }
        if !force, let lastRun, Date().timeIntervalSince(lastRun) < minimumInterval { return }
        guard let session = try? await supabase.auth.session else { return }

        running = true
        defer { running = false }
        lastRun = Date()

        let uid = session.user.id
        if userId != uid {
            // Signed in as someone else: the old service points at the
            // previous user's feed file.
            userId = uid
            service = NotificationCenterService(userId: uid, weatherService: WeatherService())
            socialEventsStarted = false
        }
        guard let service else { return }

        let profile = try? await ProfileRepository().fetch(userId: uid)
        let notif = profile?.notif ?? NotificationSettings()

        let trips = (try? await TripRepository().fetchTrips()) ?? []
        for owned in trips {
            await service.checkTripReminders(trip: owned.trip, notif: notif)
            await service.checkWeatherChange(trip: owned.trip, notif: notif)
        }
        await service.checkBotNotification()
        await socialEvents.catchUpMissedEvents(myUserId: uid, notificationCenter: service)
        if !socialEventsStarted {
            socialEventsStarted = true
            await socialEvents.start(myUserId: uid, notificationCenter: service)
        }
    }

    /// Records a one-off event the user just caused, the way newTrip.html
    /// and joinTrip.html call `pushNotification()` directly rather than
    /// waiting for the next check pass.
    func record(type: NotificationType, text: String, tripName: String?, dedupId: String) async {
        guard let session = try? await supabase.auth.session else { return }
        let uid = session.user.id
        if userId != uid {
            userId = uid
            service = NotificationCenterService(userId: uid, weatherService: WeatherService())
            socialEventsStarted = false
        }
        await service?.record(type: type, text: text, tripName: tripName, dedupId: dedupId)
    }

    func stop() {
        Task { await socialEvents.stop() }
        socialEventsStarted = false
    }
}

@MainActor
@Observable
final class NotificationsViewModel {
    private(set) var notifications: [NotificationEntry] = []
    var isLoading = true

    private var service: NotificationCenterService? { NotificationChecks.shared.service }

    /// The screen no longer owns the check pass — it asks for one (which is
    /// usually a no-op, because the app shell has already run it) and then
    /// renders whatever the feed holds.
    func runChecksAndLoad() async {
        isLoading = true
        defer { isLoading = false }
        await NotificationChecks.shared.run()
        await refresh()
    }

    func refresh() async {
        guard let service else { return }
        notifications = await service.allNotifications()
    }

    func markRead(_ entry: NotificationEntry) async {
        guard let service else { return }
        await service.markRead(id: entry.id)
        await refresh()
    }

    func markAllRead() async {
        guard let service else { return }
        await service.markAllRead()
        await refresh()
    }

    func clearAll() async {
        guard let service else { return }
        await service.clearAll()
        await refresh()
    }

    func stop() {}
}
