import Foundation

/// Port of index.js's `fetchWeather()` — the Home dashboard's rich
/// current-conditions + 7-day-forecast display, distinct from
/// `WeatherService` (which only derives hot/cold/rainy/etc. boolean flags
/// for the packing engine). Separate actor so this purely-cosmetic
/// dashboard feature can never affect the tested packing-suggestion path.
actor DashboardWeatherService {
    struct ForecastDay: Sendable {
        let label: String
        let code: Int
        let icon: String
        let hi: Int
        /// Nil when the API omitted the field; the forecast strip hides the
        /// row rather than printing a fabricated number.
        let lo: Int?
        /// "Dec 6" — the web strip shows the date under the weekday.
        let dateLabel: String
        let precipChance: Int?
    }

    struct CurrentWeather: Sendable {
        let temp: Int
        let feelsLike: Int
        let humidity: Int
        let wind: Int
        let icon: String
        let code: Int
        let days: [ForecastDay]
    }

    private struct CacheEntry {
        let weather: CurrentWeather
        let fetchedAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private let ttl: TimeInterval = 15 * 60

    // Port of index.js's WMO / WMO_LABEL_KEY tables.
    private static let emoji: [Int: String] = [
        0: "☀️", 1: "🌤️", 2: "⛅", 3: "☁️", 45: "🌫️", 48: "🌫️",
        51: "🌦️", 53: "🌦️", 55: "🌧️", 61: "🌧️", 63: "🌧️", 65: "🌧️",
        71: "🌨️", 73: "🌨️", 75: "❄️", 80: "🌦️", 81: "🌧️", 82: "⛈️",
        95: "⛈️", 96: "⛈️", 99: "⛈️",
    ]

    static func icon(for code: Int) -> String { emoji[code] ?? "🌡️" }

    private struct CurrentBlock: Decodable {
        let temperature2m: Double
        let apparentTemperature: Double
        let relativeHumidity2m: Double
        let windSpeed10m: Double
        let weatherCode: Int
        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case apparentTemperature = "apparent_temperature"
            case relativeHumidity2m = "relative_humidity_2m"
            case windSpeed10m = "wind_speed_10m"
            case weatherCode = "weather_code"
        }
    }

    private struct DailyBlock: Decodable {
        let time: [String]
        let weatherCode: [Int]
        let temperature2mMax: [Double]
        // temperature_2m_min was already being requested and then thrown
        // away; the forecast strip shows a low per day, like the web does.
        let temperature2mMin: [Double]?
        let precipitationProbabilityMax: [Double]?
        enum CodingKeys: String, CodingKey {
            case time
            case weatherCode = "weather_code"
            case temperature2mMax = "temperature_2m_max"
            case temperature2mMin = "temperature_2m_min"
            case precipitationProbabilityMax = "precipitation_probability_max"
        }
    }

    private struct ForecastResponse: Decodable {
        let current: CurrentBlock
        let daily: DailyBlock
    }

    func weather(for destination: String, language: String?) async -> CurrentWeather? {
        let key = destination.lowercased()
        if let cached = cache[key], Date().timeIntervalSince(cached.fetchedAt) < ttl {
            return cached.weather
        }
        guard let place = await OpenMeteoClient.geocodeLookup(city: destination, language: language ?? "en") else {
            return cache[key]?.weather
        }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "wind_speed_unit", value: "mph"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "7"),
        ]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(ForecastResponse.self, from: data)
        else {
            return cache[key]?.weather
        }

        let calendar = Calendar(identifier: .gregorian)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.dateFormat = "EEE"
        let monthDayFormatter = DateFormatter()
        monthDayFormatter.dateFormat = "MMM d"

        let days = response.daily.time.indices.map { i -> ForecastDay in
            let code = response.daily.weatherCode[i]
            let date = formatter.date(from: response.daily.time[i])
            let label: String
            if i == 0 {
                label = "Today"
            } else if let date {
                label = weekdayFormatter.string(from: date)
            } else {
                label = ""
            }
            let lo = response.daily.temperature2mMin.flatMap { $0.indices.contains(i) ? Int($0[i].rounded()) : nil }
            let precip = response.daily.precipitationProbabilityMax.flatMap { $0.indices.contains(i) ? Int($0[i].rounded()) : nil }
            return ForecastDay(
                label: label,
                code: code,
                icon: Self.icon(for: code),
                hi: Int(response.daily.temperature2mMax[i].rounded()),
                lo: lo,
                dateLabel: date.map { monthDayFormatter.string(from: $0) } ?? "",
                precipChance: precip
            )
        }

        let weather = CurrentWeather(
            temp: Int(response.current.temperature2m.rounded()),
            feelsLike: Int(response.current.apparentTemperature.rounded()),
            humidity: Int(response.current.relativeHumidity2m.rounded()),
            wind: Int(response.current.windSpeed10m.rounded()),
            icon: Self.icon(for: response.current.weatherCode),
            code: response.current.weatherCode,
            days: days
        )
        cache[key] = CacheEntry(weather: weather, fetchedAt: Date())
        return weather
    }
}
