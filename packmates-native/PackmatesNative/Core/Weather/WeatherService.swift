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

    /// Returns nil if there's no usable cached-or-fresh forecast (no
    /// destination, geocoding failed, or the forecast fetch failed with
    /// nothing cached yet) — callers should build the profile from the
    /// static destination/season guess alone in that case.
    func liveFlags(for trip: Trip) async -> LiveWeatherFlags? {
        guard !trip.destination.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }

        if let cached = cache[trip.id], Date().timeIntervalSince(cached.fetchedAt) < throttleInterval {
            return cached.flags
        }

        guard let daily = await Self.fetchDailyForecast(city: trip.destination, lang: trip.destinationLang ?? "en") else {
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

    private static func fetchDailyForecast(city: String, lang: String) async -> DailyForecast? {
        guard let place = await OpenMeteoClient.geocodeLookup(city: city, language: lang) else { return nil }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,wind_speed_10m_max"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "wind_speed_unit", value: "mph"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "7"),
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
