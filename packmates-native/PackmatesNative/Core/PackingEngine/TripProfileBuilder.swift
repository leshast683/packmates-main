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
    /// Real forecast tags ("warm"/"cold"/"rain"/"snow"/"wind") captured
    /// once at trip creation for this trip's actual dates and
    /// destination (OpenMeteoClient.fetchWeather + weatherToTags) — see
    /// the comment at its use below for why this now outranks the
    /// static destination/month guess instead of just adding to it.
    let weatherTags: [String]

    // A stored property with an inline default (`= []` on the
    // declaration itself) drops out of Swift's synthesized memberwise
    // init entirely rather than becoming an optional parameter — this
    // explicit init is what actually makes weatherTags: optional at
    // call sites while still being a normal settable property.
    init(destination: String, fromDate: String?, destinationCountry: String?, activityCategories: [String], id: String?, weatherTags: [String] = []) {
        self.destination = destination
        self.fromDate = fromDate
        self.destinationCountry = destinationCountry
        self.activityCategories = activityCategories
        self.id = id
        self.weatherTags = weatherTags
    }
}

/// Live-forecast override, as polled by WeatherService (ported from
/// notifications.js's checkWeatherChange(), Phase 2.4) — an actual live
/// forecast beats the static destination/season guess below.
struct LiveWeatherFlags: Codable, Equatable {
    var hot = false
    var cold = false
    var snowy = false
    var rainy = false
    var windy = false
}

/// Per-trip live-forecast cache, keyed exactly as web keys its own
/// (`pm_wx_live_<tripId>` in localStorage).
///
/// Web reads this store from inside buildTripProfile, so EVERY caller —
/// dashboard ring, profile list, packing list — folds the same override
/// in automatically. Native took the flags as a parameter instead, so
/// only the packing list ever had them: a Barcelona trip whose live
/// forecast had turned windy counted 92 items on the list and 90 on Home
/// and Profile. Reading the store here is what makes those agree.
enum LiveWeatherStore {
    private static func key(_ tripId: String) -> String { "pm_wx_live_\(tripId)" }

    static func get(tripId: String?) -> LiveWeatherFlags? {
        guard let tripId, !tripId.isEmpty,
              let data = UserDefaults.standard.data(forKey: key(tripId)) else { return nil }
        return try? JSONDecoder().decode(LiveWeatherFlags.self, from: data)
    }

    static func set(_ flags: LiveWeatherFlags, tripId: String) {
        guard let data = try? JSONEncoder().encode(flags) else { return }
        UserDefaults.standard.set(data, forKey: key(tripId))
    }
}

enum TripProfileBuilder {
    // MARK: - Destination lists (verbatim from lib/packing-items.js)

    static let beachDests = ["miami", "hawaii", "bali", "cancun", "maldives", "ibiza", "florida", "bahamas", "caribbean", "phuket", "tulum", "cabo", "st. lucia", "dominican", "jamaica", "aruba", "barbados", "key west", "malibu", "santa monica", "san diego", "costa rica", "rio", "kopaonik"]
    static let skiDests = ["aspen", "vail", "whistler", "verbier", "zermatt", "alps", "jackson hole", "tahoe", "banff", "park city", "breckenridge", "steamboat", "telluride", "killington", "courchevel"]
    static let sarongDests = ["bali", "thailand", "sri lanka", "malaysia", "maldives", "philippines", "fiji", "tanzania", "kenya", "seychelles", "mauritius"]
    // Destination-name weather guessing (an "always cold" list, a "rainy
    // cities" list, a "four-season cities snow in Dec/Jan/Feb" rule,
    // etc.) used to seed hot/cold/snowy/rainy/windy before any real
    // forecast was available, and that guess could still win even once
    // a real one was. That's how a December Lisbon trip at 45-63°F with
    // no snow in the actual forecast ended up with "Cold"/"Snowy"/
    // "Windy" tags and snow boots/a puffer jacket/hand warmers
    // suggested — the city-name/month rule, not the real weather.
    // Removed entirely: every destination's weather flags now come only
    // from the real forecast below (or stay false if none was ever
    // recorded), never from its name or the month. beachDests/skiDests/
    // sarongDests above are unrelated to weather — they drive the
    // beach/ski *activity* flags and the sarong suggestion, which
    // legitimately depend on where you're going, not what today's
    // forecast says.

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
        let sarongDest = sarongDests.contains { dest.contains($0) }

        // Weather flags: real forecast only, never a destination-name or
        // month guess (see the removed destination lists above). Default
        // to false — "no known weather hazard" — rather than guessing,
        // when there's no real data to go on at all.
        var hot = false, cold = false, snowy = false, rainy = false, windy = false
        var freezing = false
        var bitterCold = false

        // Real forecast, captured once at trip creation (NewTripViewModel
        // via OpenMeteoClient.fetchWeather/weatherToTags) for the trip's
        // actual dates and destination. Only a trip saved before this
        // field existed has no weatherTags at all (not even an empty
        // array); for every other trip, this is the sole source for
        // these five flags.
        if !input.weatherTags.isEmpty {
            hot = input.weatherTags.contains("warm")
            cold = input.weatherTags.contains("cold")
            snowy = input.weatherTags.contains("snow")
            freezing = input.weatherTags.contains("freeze")
            bitterCold = input.weatherTags.contains("hardfreeze")
            rainy = input.weatherTags.contains("rain")
            windy = input.weatherTags.contains("wind")
        }

        // Live weather override: WeatherService polls the forecast for
        // the current trip every so often while it's upcoming and caches
        // what it actually saw. This one stays additive/upgrade-only
        // (never clears a flag the real-forecast block above already
        // set) — it exists to catch the weather genuinely shifting after
        // the trip was created, not to second-guess that snapshot.
        // Falls back to whatever WeatherService last stored for this trip,
        // the same way web's buildTripProfile reads pm_wx_live_<id>.
        let liveWeather = liveWeather ?? LiveWeatherStore.get(tripId: input.id)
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

        // Snow implies cold; cold does NOT imply snow. Stating the one true
        // direction here means Cold Weather items can each just test `cold`
        // instead of repeating `|| p.snowy`, and no item has to guess at the
        // forecast. The reverse implication is exactly the bug that put snow
        // boots and hand warmers on a 45-63°F rain-only Lisbon trip.
        // Snow on the ground means hands-and-ears cold whatever the
        // thermometer says — and it keeps every trip saved before the
        // `freeze` tag existed behaving exactly as it did.
        if bitterCold { freezing = true }
        if snowy { freezing = true }
        // Freezing implies cold; cold does not imply freezing.
        if freezing { cold = true }
        if snowy { cold = true }

        // Activities can modify the weather profile.
        if beach { hot = true }
        // Snow Sports is an activity, not a forecast: it implies cold-weather
        // gear, but must NOT fabricate `snowy` — that flag is reserved for
        // real snow in the forecast (otherwise a ski-themed Lisbon trip gets
        // Snowy Weather items with no snow anywhere in its forecast).
        if ski { cold = true }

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
            hot: hot, cold: cold, freezing: freezing, bitterCold: bitterCold, snowy: snowy, rainy: rainy, windy: windy,
            beach: beach, ski: ski, hiking: hiking, camping: camping, swimming: swimming,
            gym: gym, business: business, nightOut: nightOut, baby: baby,
            themePark: themePark, festival: festival, roadTrip: roadTrip,
            citySightseeing: citySightseeing, dining: dining, cruise: cruise,
            isInternational: isInternational, springAllergy: springAllergy, sarongDest: sarongDest
        )
    }
}
