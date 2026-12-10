import Testing
@testable import PackmatesNative
import Foundation

/// These used to assert that a real Dubai forecast trips the 85°F "hot"
/// flag, on the premise that Dubai is hot "almost any time of year". It
/// isn't: mid-December tops out around 82°F, so the suite failed for a
/// reason that had nothing to do with notification logic. The dates were
/// pinned literals too, which had quietly drifted into the past — and a
/// trip that's already over gets no forecast at all.
///
/// What's actually worth testing here is the notification logic, which is
/// deterministic. So the flags are seeded into the per-trip store that
/// WeatherService falls back to, instead of being wished for from real
/// weather. The live network path still has coverage in the smoke test at
/// the bottom, which asserts only what is true regardless of the weather.
@Suite("Weather-change notifications")
struct WeatherChangeNotificationTests {
    /// A destination with no dates: `fetchDailyForecast` bails before it
    /// even geocodes, so `liveFlags` falls through to whatever
    /// `LiveWeatherStore` holds — no network, same code path as a device
    /// that's offline with a cached forecast.
    private func tripWithSeededFlags(id: String, _ flags: LiveWeatherFlags) -> Trip {
        LiveWeatherStore.set(flags, tripId: id)
        return Trip(
            id: id, name: nil, destination: "Dubai",
            destinationLang: "en", destinationCountry: "United Arab Emirates",
            fromDate: nil, toDate: nil, travelers: 1,
            activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: nil, weatherTags: [], createdAt: nil, ownerEmail: nil, imageUrl: nil
        )
    }

    @Test("a hot forecast produces the correct notification")
    func hotForecastProducesNotification() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = tripWithSeededFlags(id: "weather-test-hot-\(UUID().uuidString)", LiveWeatherFlags(hot: true))

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        let notifs = await service.allNotifications()

        #expect(notifs.count == 1)
        #expect(notifs.first?.type == .weather)
        #expect(notifs.first?.text.contains("Dubai") == true)
    }

    @Test("rain outranks every other flag, and only one notification fires per check")
    func priorityOrderMatchesWeb() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        // Every flag true at once: web fires on the first in priority
        // order (rainy) and stops.
        let trip = tripWithSeededFlags(
            id: "weather-test-priority-\(UUID().uuidString)",
            LiveWeatherFlags(hot: true, cold: true, snowy: true, rainy: true, windy: true)
        )

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        let notifs = await service.allNotifications()

        #expect(notifs.count == 1)
        let rainCopy = I18n.tr("notif.weather.rainy", ["destination": "Dubai"], language: "en")
        #expect(notifs.first?.text == rainCopy)
    }

    @Test("checking the same trip twice doesn't duplicate the same-day notification")
    func sameDayDedup() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = tripWithSeededFlags(id: "weather-test-dedup-\(UUID().uuidString)", LiveWeatherFlags(hot: true))

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        let notifs = await service.allNotifications()
        #expect(notifs.count == 1)
    }

    @Test("reminders switched off means no weather notification at all")
    func respectsRemindersSetting() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = tripWithSeededFlags(id: "weather-test-off-\(UUID().uuidString)", LiveWeatherFlags(rainy: true))

        var notif = NotificationSettings()
        notif.reminders = false
        await service.checkWeatherChange(trip: trip, notif: notif)

        #expect(await service.allNotifications().isEmpty)
    }

    /// Exercises the real network path without asserting anything about
    /// the weather, which is what made the old test flaky. Whatever the
    /// forecast says, one check can never produce more than one entry.
    @Test("a live forecast for a real trip produces at most one notification", .enabled(if: pmLiveTestPassword != nil,
           "Hits the live Open-Meteo API; grouped with the other live tests."))
    func liveForecastSmokeTest() async throws {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        let from = f.string(from: Calendar.current.date(byAdding: .day, value: 3, to: Date())!)
        let to = f.string(from: Calendar.current.date(byAdding: .day, value: 7, to: Date())!)

        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = Trip(
            id: "weather-live-\(UUID().uuidString)", name: nil, destination: "Reykjavik",
            destinationLang: "en", destinationCountry: "Iceland",
            fromDate: from, toDate: to, travelers: 1,
            activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: nil, weatherTags: [], createdAt: nil, ownerEmail: nil, imageUrl: nil
        )

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        #expect(await service.allNotifications().count <= 1)
    }
}
