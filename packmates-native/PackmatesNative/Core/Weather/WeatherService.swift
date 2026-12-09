import Foundation

/// Port of notifications.js's checkWeatherChange()/_fetchDailyForecast()/
/// _deriveWeatherFlags() — polls the real forecast for a trip's
/// destination and derives the hot/cold/snowy/rainy/windy override that
/// TripProfileBuilder folds in ahead of the static destination/season
/// guess. Not tied to any one screen (matches the plan's note that this
/// needs "a home" independent of a future Notifications screen).
///
/// Scope note: the web app persists its cache to localStorage so it
/// survives across page loads/days; this actor's cache is in-memory only
/// (resets each app launch). The 6h per-trip throttle still prevents
/// repeated calls within a session — persisting across launches can be
/// added later without changing this architecture, per the plan's "no
/// background-fetch infrastructure needed yet" scope for Phase 2.
actor WeatherService {
    private struct CacheEntry {
        let flags: LiveWeatherFlags
        let fetchedAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private let throttleInterval: TimeInterval = 6 * 3600

    // Independently tuned from OpenMeteoClient's newTrip weather-preview
    // thresholds (°C/km/h/mm there vs °F/mph here) — deliberately separate
    // in the web app too, do not unify.
    static let hotThreshold = 85.0
    static let coldThreshold = 45.0
    static let windThreshold = 20.0
    static let rainCodes: Set<Int> = [51, 53, 55, 61, 63, 65, 80, 81, 82, 95, 96, 99]
    static let snowCodes: Set<Int> = [71, 73, 75, 77, 85, 86]

    /// Trip dates are plain "YYYY-MM-DD" strings throughout. Parsed in the
    /// LOCAL zone, not UTC, because the only thing done with them here is
    /// comparing against today and handing the range back to the forecast
    /// API — which is exactly what `new Date(fromDate + 'T00:00:00')` does
    /// on web. (The engine's month extraction deliberately avoids Date
    /// entirely; that's a different problem with a different answer.)
    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// Returns nil if there's no usable cached-or-fresh forecast (no
    /// destination, geocoding failed, or the forecast fetch failed with
    /// nothing cached yet) — callers should build the profile from the
    /// static destination/season guess alone in that case.
    func liveFlags(for trip: Trip) async -> LiveWeatherFlags? {
        guard !trip.destination.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }

        if let cached = cache[trip.id], Date().timeIntervalSince(cached.fetchedAt) < throttleInterval {
            return cached.flags
        }

        guard let daily = await Self.fetchDailyForecast(
            city: trip.destination,
            lang: trip.destinationLang ?? "en",
            fromDate: trip.fromDate,
            toDate: trip.toDate
        ) else {
            // Matches the web app: a failed fetch doesn't clear an
            // existing cache, it just skips updating it.
            return cache[trip.id]?.flags ?? LiveWeatherStore.get(tripId: trip.id)
        }

        let flags = Self.deriveFlags(daily)
        cache[trip.id] = CacheEntry(flags: flags, fetchedAt: Date())
        /* Also persisted, because TripProfileBuilder reads it for every
           screen that counts items — not just the one that asked for the
           fetch — and because the in-memory cache above resets each
           launch while web's localStorage one does not. */
        LiveWeatherStore.set(flags, tripId: trip.id)
        return flags
    }

    private struct DailyForecast: Decodable {
        let weatherCode: [Int]?
        let temperature2mMax: [Double]?
        let temperature2mMin: [Double]?
        let windSpeed10mMax: [Double]?

        enum CodingKeys: String, CodingKey {
            case weatherCode = "weather_code"
            case temperature2mMax = "temperature_2m_max"
            case temperature2mMin = "temperature_2m_min"
            case windSpeed10mMax = "wind_speed_10m_max"
        }
    }

    private struct ForecastResponse: Decodable {
        let daily: DailyForecast?
    }

    /// The forecast for the TRIP's dates, not the next seven days.
    ///
    /// This asked for `forecast_days=7` from today, which is the exact bug
    /// notifications.js documents having fixed on web: a trip a week out
    /// had its packing list adapted to whatever the destination happens to
    /// be doing right now. A Dec 16-23 Barcelona trip was being read off
    /// Dec 9-15 — dry that week, wet during the trip — so native counted
    /// 90 items where web counted 92.
    ///
    /// Skipped entirely, rather than fetched for an irrelevant window, for
    /// a trip already finished or one starting more than 15 days out: no
    /// real forecast reaches past that, and it's the same cutoff the trip
    /// creation flow uses for its own first weather snapshot.
    private static func fetchDailyForecast(city: String, lang: String, fromDate: String?, toDate: String?) async -> DailyForecast? {
        guard let fromDate, let toDate,
              let start = isoDateFormatter.date(from: fromDate),
              let end = isoDateFormatter.date(from: toDate) else { return nil }
        let today = Calendar(identifier: .gregorian).startOfDay(for: Date())
        guard end >= today else { return nil }                       // already over
        guard let cutoff = Calendar.current.date(byAdding: .day, value: 15, to: today),
              start <= cutoff else { return nil }                    // too far out to forecast
        let rangeStart = start < today ? today : start               // may already be underway

        guard let place = await OpenMeteoClient.geocodeLookup(city: city, language: lang) else { return nil }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,wind_speed_10m_max"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "wind_speed_unit", value: "mph"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "start_date", value: isoDateFormatter.string(from: rangeStart)),
            URLQueryItem(name: "end_date", value: isoDateFormatter.string(from: end)),
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
            guard let daily = decoded.daily, let codes = daily.weatherCode, !codes.isEmpty else { return nil }
            return daily
        } catch {
            return nil
        }
    }

    /// Any single day tripping a threshold is enough — packing has to
    /// cover the worst day of the trip, not the average.
    private static func deriveFlags(_ daily: DailyForecast) -> LiveWeatherFlags {
        let codes = daily.weatherCode ?? []
        let maxT = daily.temperature2mMax ?? []
        let minT = daily.temperature2mMin ?? []
        let wind = daily.windSpeed10mMax ?? []
        return LiveWeatherFlags(
            hot: maxT.contains { $0 >= hotThreshold },
            cold: minT.contains { $0 < coldThreshold },
            snowy: codes.contains { snowCodes.contains($0) },
            rainy: codes.contains { rainCodes.contains($0) },
            windy: wind.contains { $0 >= windThreshold }
        )
    }
}
