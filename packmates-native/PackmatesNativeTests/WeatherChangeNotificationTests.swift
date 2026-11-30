import Testing
@testable import PackmatesNative
import Foundation

/// Live test against the real Open-Meteo forecast API (no mocking) — uses
/// Dubai, where the 85°F "hot" threshold is reliably tripped by the
/// near-term forecast almost any time of year, to get a deterministic
/// real flag without needing to force WeatherService's internal state.
@Suite("Weather-change notifications (live)")
struct WeatherChangeNotificationTests {
    @Test("a real hot-flag forecast produces the correct notification and dedup key")
    func realHotForecastProducesNotification() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = Trip(
            id: "weather-test-trip", name: nil, destination: "Dubai",
            destinationLang: "en", destinationCountry: "United Arab Emirates",
            fromDate: "2026-07-01", toDate: "2026-07-05", travelers: 1,
            activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: nil, weatherTags: [], createdAt: nil, ownerEmail: nil, imageUrl: nil
        )

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        let notifs = await service.allNotifications()

        #expect(notifs.count == 1)
        #expect(notifs.first?.type == .weather)
        #expect(notifs.first?.text.contains("Dubai") == true)
    }

    @Test("checking the same trip twice doesn't duplicate the same-day notification")
    func sameDayDedup() async throws {
        let service = NotificationCenterService(userId: UUID(), weatherService: WeatherService())
        let trip = Trip(
            id: "weather-test-trip-2", name: nil, destination: "Dubai",
            destinationLang: "en", destinationCountry: "United Arab Emirates",
            fromDate: "2026-07-01", toDate: "2026-07-05", travelers: 1,
            activityCategories: [], activities: [], notes: nil, airline: nil,
            inviteCode: nil, weatherTags: [], createdAt: nil, ownerEmail: nil, imageUrl: nil
        )

        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        await service.checkWeatherChange(trip: trip, notif: NotificationSettings())
        let notifs = await service.allNotifications()
        #expect(notifs.count == 1)
    }
}
