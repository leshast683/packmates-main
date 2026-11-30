import Foundation

/// Minimal trip fields needed to build a TripProfile — mirrors the subset
/// of the `trips.data` jsonb shape that buildTripProfile() reads.
struct TripProfileInput {
    let destination: String
    /// Always "YYYY-MM-DD" (an HTML date-input value), or nil.
    let fromDate: String?
    /// nil for trips saved before this was tracked, or a typed destination
    /// with no picked geocoding suggestion.
    let destinationCountry: String?
    let activityCategories: [String]
    /// Used to key the live-weather cache; nil for a trip not yet saved.
    let id: String?
}

/// Live-forecast override, as polled by WeatherService (ported from
/// notifications.js's checkWeatherChange(), Phase 2.4) — an actual live
/// forecast beats the static destination/season guess below.
struct LiveWeatherFlags {
    var hot = false
    var cold = false
    var snowy = false
    var rainy = false
    var windy = false
}

enum TripProfileBuilder {
    // MARK: - Destination lists (verbatim from lib/packing-items.js)

    static let beachDests = ["miami", "hawaii", "bali", "cancun", "maldives", "ibiza", "florida", "bahamas", "caribbean", "phuket", "tulum", "cabo", "st. lucia", "dominican", "jamaica", "aruba", "barbados", "key west", "malibu", "santa monica", "san diego", "costa rica", "rio", "kopaonik"]
    static let skiDests = ["aspen", "vail", "whistler", "verbier", "zermatt", "alps", "jackson hole", "tahoe", "banff", "park city", "breckenridge", "steamboat", "telluride", "killington", "courchevel"]
    static let alwaysCold = ["alaska", "iceland", "norway", "sweden", "finland", "greenland", "lapland", "siberia", "antarctica", "faroe"]
    static let rainyDests = ["london", "amsterdam", "portland", "seattle", "dublin", "edinburgh", "vancouver", "brussels", "glasgow", "bergen", "reykjavik"]
    static let hotDryDests = ["las vegas", "phoenix", "dubai", "doha", "riyadh", "cairo", "marrakech", "tucson", "palm springs", "abu dhabi"]
    static let windyDests = ["chicago", "wellington", "cape town", "patagonia", "scotland", "ireland", "netherlands", "ireland", "north sea"]
    static let sarongDests = ["bali", "thailand", "sri lanka", "malaysia", "maldives", "philippines", "fiji", "tanzania", "kenya", "seychelles", "mauritius"]
    static let fourSeason = ["new york", "nyc", "chicago", "boston", "montreal", "toronto", "moscow", "berlin", "warsaw", "denver", "minneapolis", "detroit", "cleveland", "buffalo", "milwaukee", "philadelphia", "pittsburgh", "cincinnati", "columbus", "indianapolis", "kansas city", "st. louis", "omaha", "baltimore", "washington", "paris", "vienna", "budapest", "prague", "milan", "zurich", "munich", "frankfurt", "amsterdam", "lviv", "kyiv", "krakow", "riga", "vilnius", "tallinn", "sofia", "bucharest", "belgrade", "zagreb", "ljubljana", "bratislava", "rome", "madrid", "barcelona", "lisbon", "athens", "oslo", "stockholm", "helsinki", "copenhagen", "brussels", "antwerp", "lyon", "marseille", "istanbul", "tbilisi", "yerevan", "baku", "minsk", "chisinau", "sarajevo", "skopje", "tirana", "podgorica"]

    /// Port of buildTripProfile(). `fromDate`'s month is extracted via
    /// STRING SLICING, never `Date`/`Calendar` parsing — the web app
    /// deliberately avoids `new Date(...).getMonth()` here because it can
    /// silently shift by a day in timezones behind UTC (e.g. "2026-06-01"
    /// parses as UTC midnight, which is still May 31 evening in US
    /// timezones), corrupting month-boundary logic like springAllergy.
    static func build(_ input: TripProfileInput, liveWeather: LiveWeatherFlags? = nil) -> TripProfile {
        let dest = input.destination.lowercased()
        let month: Int? = {
            guard let fromDate = input.fromDate, fromDate.count >= 7 else { return nil }
            let monthSlice = fromDate.dropFirst(5).prefix(2)
            return Int(monthSlice)
        }()
        let sel = input.activityCategories

        let isBeachDest = beachDests.contains { dest.contains($0) }
        let isSkiDest = skiDests.contains { dest.contains($0) }
        let isColdDest = alwaysCold.contains { dest.contains($0) }
        let isRainyDest = rainyDests.contains { dest.contains($0) }
        let isHotDryDest = hotDryDests.contains { dest.contains($0) }
        let isWindyDest = windyDests.contains { dest.contains($0) }
        let isFourSeason = fourSeason.contains { dest.contains($0) }
        let sarongDest = sarongDests.contains { dest.contains($0) }

        // Start from destination character.
        var hot = isBeachDest || isHotDryDest
        var cold = isColdDest || isSkiDest
        var snowy = isColdDest || isSkiDest
        var rainy = isRainyDest
        var windy = isWindyDest || isRainyDest

        // Override with seasonal data for four-season cities.
        if let month, isFourSeason, !isBeachDest, !isSkiDest {
            hot = [6, 7, 8].contains(month)
            cold = [11, 12, 1, 2, 3].contains(month)
            snowy = [12, 1, 2].contains(month)
            rainy = [4, 5, 9, 10].contains(month)
            windy = rainy || cold
        }

        // Live weather override: an actual live forecast beats the static
        // destination/season guess above.
        if let liveWeather {
            if liveWeather.hot { hot = true }
            if liveWeather.cold { cold = true }
            if liveWeather.snowy { snowy = true }
            if liveWeather.rainy { rainy = true }
            if liveWeather.windy || liveWeather.rainy { windy = true }
        }

        // Activity flags (user chips + destination).
        let beach = isBeachDest || sel.contains("Beach")
        let ski = isSkiDest || sel.contains("Snow Sports")
        let hiking = sel.contains("Hiking")
        let camping = sel.contains("Camping")
        let swimming = beach || sel.contains("Swimming")
        let gym = sel.contains("Gym")
        let business = sel.contains("Business Trip")
        let nightOut = sel.contains("Night Out")
        let baby = sel.contains("Baby")
        let themePark = sel.contains("Theme Park")
        let festival = sel.contains("Festival")
        let roadTrip = sel.contains("Road Trip")
        let citySightseeing = sel.contains("City Sightseeing")
        let dining = sel.contains("Dining")
        let cruise = sel.contains("Cruise")

        // Activities can modify the weather profile.
        if beach { hot = true }
        if ski { cold = true; snowy = true }

        // Unknown destinationCountry defaults to international: suggesting
        // Passport when it isn't needed is a minor inconvenience, silently
        // dropping it from a real international trip is a much worse one.
        let isInternational: Bool
        if let country = input.destinationCountry {
            isInternational = country != "United States"
        } else {
            isInternational = true
        }

        // Spring allergy (tree/grass pollen) season: trip start falls in
        // March through May inclusive.
        let springAllergy = month.map { $0 >= 3 && $0 <= 5 } ?? false

        return TripProfile(
            hot: hot, cold: cold, snowy: snowy, rainy: rainy, windy: windy,
            beach: beach, ski: ski, hiking: hiking, camping: camping, swimming: swimming,
            gym: gym, business: business, nightOut: nightOut, baby: baby,
            themePark: themePark, festival: festival, roadTrip: roadTrip,
            citySightseeing: citySightseeing, dining: dining, cruise: cruise,
            isInternational: isInternational, springAllergy: springAllergy, sarongDest: sarongDest
        )
    }
}
