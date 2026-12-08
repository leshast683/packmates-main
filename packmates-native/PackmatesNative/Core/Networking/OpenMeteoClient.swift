import Foundation

/// Port of newTrip.html's geocoding + forecast/historical weather calls.
/// Plain URLSession — Open-Meteo needs no API key and no SDK.
enum OpenMeteoClient {
    struct GeocodingResult: Decodable, Sendable, Identifiable {
        let name: String
        let latitude: Double
        let longitude: Double
        let country: String?
        let admin1: String?
        let featureCode: String?

        var id: String { "\(name)-\(latitude)-\(longitude)" }

        enum CodingKeys: String, CodingKey {
            case name, latitude, longitude, country, admin1
            case featureCode = "feature_code"
        }
    }

    private struct GeocodingResponse: Decodable {
        let results: [GeocodingResult]?
    }

    /// Autocomplete suggestions — keeps only populated places (drops
    /// countries/admin regions/continents), capped at 6, matching
    /// fetchSuggestions() exactly.
    static func suggestions(for query: String, language: String) async -> [GeocodingResult] {
        guard var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else { return [] }
        components.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "12"),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url else { return [] }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
            let all = decoded.results ?? []
            return all.filter { result in
                let fc = result.featureCode ?? ""
                return fc.hasPrefix("PPL") || fc.hasPrefix("PPLA") || fc == "PPLC"
            }.prefix(6).map { $0 }
        } catch {
            return []
        }
    }

    /// Single best-match lookup (count=1, unfiltered by place type) — used
    /// to resolve coordinates for a weather fetch, distinct from
    /// `suggestions(for:)`'s autocomplete-dropdown semantics (count=12,
    /// filtered to populated places). Matches geocodeLookup() exactly.
    static func geocodeLookup(city: String, language: String) async -> GeocodingResult? {
        guard var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else { return nil }
        components.queryItems = [
            URLQueryItem(name: "name", value: city),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
            return decoded.results?.first
        } catch {
            return nil
        }
    }

    struct WeatherSummary: Sendable {
        let tempMax: Double?
        let tempMin: Double?
        let windMax: Double?
        let totalRainMm: Double
        let totalSnowCm: Double
        let avgPrecipProb: Double?
    }

    private struct ForecastResponse: Decodable {
        struct Hourly: Decodable {
            let temperature2m: [Double?]?
            let precipitationProbability: [Double?]?
            let precipitation: [Double?]?
            let rain: [Double?]?
            let snowfall: [Double?]?
            let windSpeed10m: [Double?]?

            enum CodingKeys: String, CodingKey {
                case temperature2m = "temperature_2m"
                case precipitationProbability = "precipitation_probability"
                case precipitation, rain, snowfall
                case windSpeed10m = "wind_speed_10m"
            }
        }
        let hourly: Hourly?
    }

    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    /// Near-term forecast if the trip starts within 15 days, else a
    /// same-duration window exactly one year prior as a historical proxy —
    /// matching fetchWeatherData()'s branch exactly.
    static func fetchWeather(latitude: Double, longitude: Double, startDate: String, endDate: String) async -> WeatherSummary? {
        guard let tripStart = isoDateFormatter.date(from: startDate) else { return nil }
        let cutoff = Calendar(identifier: .gregorian).date(byAdding: .day, value: 15, to: Date()) ?? Date()

        var components: URLComponents
        if tripStart <= cutoff {
            /* Clamp the end to the cutoff as well. Only the START was
               checked, so a trip beginning inside the 15-day forecast
               window but ending outside it (say today+12 to today+16)
               asked for an end_date Open-Meteo rejects with a 400:
                 "Parameter 'end_date' is out of allowed range"
               That failure was silent and expensive: no weatherTags were
               saved for the trip at all, so its packing list had no cold,
               rain, snow or wind flags and quietly behaved as though the
               forecast were unknown. Forecasting the in-range part of the
               trip is far better than forecasting none of it. */
            let tripEnd = isoDateFormatter.date(from: endDate)
            let safeEnd = (tripEnd.map { $0 > cutoff } ?? false)
                ? isoDateFormatter.string(from: cutoff)
                : endDate
            components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
            components.queryItems = [
                URLQueryItem(name: "latitude", value: String(latitude)),
                URLQueryItem(name: "longitude", value: String(longitude)),
                URLQueryItem(name: "hourly", value: "temperature_2m,precipitation_probability,precipitation,rain,snowfall,wind_speed_10m"),
                URLQueryItem(name: "start_date", value: startDate),
                URLQueryItem(name: "end_date", value: safeEnd),
            ]
        } else {
            guard let end = isoDateFormatter.date(from: endDate) else { return nil }
            let durationDays = Int((end.timeIntervalSince(tripStart) / 86400).rounded())
            guard let historicalEnd = Calendar(identifier: .gregorian).date(byAdding: .year, value: -1, to: end),
                  let historicalStart = Calendar(identifier: .gregorian).date(byAdding: .day, value: -durationDays, to: historicalEnd) else {
                return nil
            }
            components = URLComponents(string: "https://archive-api.open-meteo.com/v1/archive")!
            components.queryItems = [
                URLQueryItem(name: "latitude", value: String(latitude)),
                URLQueryItem(name: "longitude", value: String(longitude)),
                URLQueryItem(name: "hourly", value: "temperature_2m,precipitation,rain,snowfall,wind_speed_10m"),
                URLQueryItem(name: "start_date", value: isoDateFormatter.string(from: historicalStart)),
                URLQueryItem(name: "end_date", value: isoDateFormatter.string(from: historicalEnd)),
            ]
        }

        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
            guard let hourly = decoded.hourly else { return nil }

            func nonNull(_ arr: [Double?]?) -> [Double] { (arr ?? []).compactMap { $0 } }
            let temps = nonNull(hourly.temperature2m)
            let winds = nonNull(hourly.windSpeed10m)
            let rain = nonNull(hourly.rain)
            let snow = nonNull(hourly.snowfall)
            let prob = nonNull(hourly.precipitationProbability)

            return WeatherSummary(
                tempMax: temps.max(),
                tempMin: temps.min(),
                windMax: winds.max(),
                totalRainMm: rain.reduce(0, +),
                totalSnowCm: snow.reduce(0, +),
                avgPrecipProb: prob.isEmpty ? nil : prob.reduce(0, +) / Double(prob.count)
            )
        } catch {
            return nil
        }
    }

    /// Thresholds here are independently tuned from WeatherService's
    /// live-forecast-change thresholds (°F/mph there vs °C/km/h/mm here) —
    /// do not unify them, they're deliberately separate in the web app too.
    static func weatherToTags(_ w: WeatherSummary) -> [String] {
        var tags: [String] = []
        if let tempMax = w.tempMax, tempMax > 28 { tags.append("warm") }
        if (w.tempMin.map { $0 < 10 } ?? false) || w.totalSnowCm > 0 { tags.append("cold") }
        // "freeze" was missing here entirely while newTrip.html emitted it,
        // so a trip created in the app only ever became `freezing` by way of
        // snow — mittens, ear muffs, a heavy coat and warm boots silently
        // never appeared on a -5C trip planned on the phone.
        if (w.tempMin.map { $0 < 0 } ?? false) || w.totalSnowCm > 0 { tags.append("freeze") }
        if w.tempMin.map({ $0 < -5 }) ?? false { tags.append("hardfreeze") }
        if w.totalRainMm > 0.5 || (w.avgPrecipProb.map { $0 > 50 } ?? false) { tags.append("rain") }
        if w.totalSnowCm > 0.25 { tags.append("snow") }
        if let windMax = w.windMax, windMax >= 38 { tags.append("wind") }
        return tags
    }
}
