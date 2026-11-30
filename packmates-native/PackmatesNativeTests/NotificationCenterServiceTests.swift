import Testing
@testable import PackmatesNative
import Foundation

@Suite("NotificationCenterService", .serialized)
struct NotificationCenterServiceTests {
    static func makeService() -> NotificationCenterService {
        NotificationCenterService(userId: UUID(), weatherService: WeatherService())
    }

    /// checkTripReminders computes `round((targetMidnightUTC - now) / 86400)`
    /// — since `fromDate` is date-only (no time component, matching a real
    /// date-input value), this rounds to `daysFromNow` only when "now" is
    /// before noon UTC, and to `daysFromNow - 1` when "now" is after noon
    /// UTC (the gap crosses the ".5 day" rounding boundary exactly at
    /// local noon UTC, every day, by construction — not a production bug,
    /// the JS version has the identical characteristic). Compensates for
    /// whichever side of noon UTC it actually is right now, so this test
    /// is deterministic regardless of what time it runs rather than
    /// flaking once a day.
    static func trip(id: String = UUID().uuidString, daysFromNow: Int) -> Trip {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date()
        let elapsedTodaySeconds = now.timeIntervalSince(utcCalendar.startOfDay(for: now))
        let isPastNoonUTC = elapsedTodaySeconds >= 12 * 3600
        let daysToAdd = daysFromNow + (isPastNoonUTC ? 1 : 0)
        let date = utcCalendar.date(byAdding: .day, value: daysToAdd, to: utcCalendar.startOfDay(for: now))!
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return Trip(
            id: id, name: nil, destination: "Testville", destinationLang: "en", destinationCountry: "United States",
            fromDate: formatter.string(from: date), toDate: formatter.string(from: date),
            travelers: 1, activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: nil, weatherTags: [], createdAt: nil, ownerEmail: nil, imageUrl: nil
        )
    }

    @Test("fires the 7-day reminder exactly at 7 days out, not before or after")
    func sevenDayReminderBoundary() async throws {
        let service = Self.makeService()
        await service.checkTripReminders(trip: Self.trip(daysFromNow: 7), notif: NotificationSettings())
        let notifs = await service.allNotifications()
        #expect(notifs.count == 1)
        #expect(notifs.first?.type == .reminder)
        #expect(notifs.first?.dedupId.hasSuffix("_7d") == true)
    }

    @Test("does not fire at 6 or 8 days out")
    func noFireOutsideBoundaries() async throws {
        let service = Self.makeService()
        await service.checkTripReminders(trip: Self.trip(daysFromNow: 6), notif: NotificationSettings())
        await service.checkTripReminders(trip: Self.trip(daysFromNow: 8), notif: NotificationSettings())
        let notifs = await service.allNotifications()
        #expect(notifs.isEmpty)
    }

    @Test("3-day and 1-day reminders fire with alert type")
    func threeDayAndOneDayReminders() async throws {
        let service = Self.makeService()
        await service.checkTripReminders(trip: Self.trip(id: "trip-3d", daysFromNow: 3), notif: NotificationSettings())
        await service.checkTripReminders(trip: Self.trip(id: "trip-1d", daysFromNow: 1), notif: NotificationSettings())
        let notifs = await service.allNotifications()
        #expect(notifs.count == 2)
        #expect(notifs.allSatisfy { $0.type == .alert })
    }

    @Test("same trip's 7-day reminder never fires twice (dedup)")
    func reminderDedupedAcrossCalls() async throws {
        let service = Self.makeService()
        let trip = Self.trip(daysFromNow: 7)
        await service.checkTripReminders(trip: trip, notif: NotificationSettings())
        await service.checkTripReminders(trip: trip, notif: NotificationSettings()) // simulates a second app launch same day
        let notifs = await service.allNotifications()
        #expect(notifs.count == 1)
    }

    @Test("reminders gate respects notif.reminders == false")
    func remindersGateOff() async throws {
        let service = Self.makeService()
        var settings = NotificationSettings()
        settings.reminders = false
        await service.checkTripReminders(trip: Self.trip(daysFromNow: 7), notif: settings)
        let notifs = await service.allNotifications()
        #expect(notifs.isEmpty)
    }

    @Test("bot notifications: capped at 2 per rolling 7-day window")
    func botNotificationCap() async throws {
        UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history")
        defer { UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history") }

        // Seed history as if 2 bot notifs already went out today.
        let now = Date().timeIntervalSince1970
        UserDefaults.standard.set([now, now], forKey: "pm_bot_notif_history")

        let service = Self.makeService()
        await service.checkBotNotification()
        let notifs = await service.allNotifications()
        #expect(notifs.isEmpty) // cap already hit, nothing new should push
    }

    @Test("bot notifications: respects the minimum 2-day gap even under the weekly cap")
    func botNotificationMinGap() async throws {
        UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history")
        defer { UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history") }

        // One notif sent an hour ago — under the cap (1 < 2) but within the 2-day gap.
        let oneHourAgo = Date().addingTimeInterval(-3600).timeIntervalSince1970
        UserDefaults.standard.set([oneHourAgo], forKey: "pm_bot_notif_history")

        let service = Self.makeService()
        await service.checkBotNotification()
        let notifs = await service.allNotifications()
        #expect(notifs.isEmpty)
    }

    @Test("bot notifications: fires when under cap and past the gap")
    func botNotificationFiresWhenAllowed() async throws {
        UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history")
        defer { UserDefaults.standard.removeObject(forKey: "pm_bot_notif_history") }

        let service = Self.makeService()
        await service.checkBotNotification()
        let notifs = await service.allNotifications()
        #expect(notifs.count == 1)
        #expect(notifs.first?.type == .social)
    }
}
