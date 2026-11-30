import Foundation
import Supabase

@MainActor
@Observable
final class NotificationsViewModel {
    private(set) var notifications: [NotificationEntry] = []
    var isLoading = true

    private var service: NotificationCenterService?
    private let socialEvents = SocialEventsManager()

    /// Runs the full check pass: trip reminders + weather changes for
    /// every trip, a bot notification roll, and catch-up on real social
    /// events — matching notifications.js's `init()`, called once per
    /// app launch (not tied to this screen being visible).
    func runChecksAndLoad() async {
        isLoading = true
        defer { isLoading = false }
        guard let session = try? await supabase.auth.session else { return }
        let userId = session.user.id

        let weatherService = WeatherService()
        let service = NotificationCenterService(userId: userId, weatherService: weatherService)
        self.service = service

        let profile = try? await ProfileRepository().fetch(userId: userId)
        let notif = profile?.notif ?? NotificationSettings()

        let trips = (try? await TripRepository().fetchTrips()) ?? []
        for owned in trips {
            await service.checkTripReminders(trip: owned.trip, notif: notif)
            await service.checkWeatherChange(trip: owned.trip, notif: notif)
        }
        await service.checkBotNotification()
        await socialEvents.catchUpMissedEvents(myUserId: userId, notificationCenter: service)
        await socialEvents.start(myUserId: userId, notificationCenter: service)

        notifications = await service.allNotifications()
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

    func stop() {
        Task { await socialEvents.stop() }
    }
}
