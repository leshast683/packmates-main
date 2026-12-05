import Testing
@testable import PackmatesNative

@Suite("TripProfileBuilder")
struct TripProfileBuilderTests {
    @Test("beach destination in July: hot and beach true, cold/snowy/ski false")
    func beachDestination() {
        let input = TripProfileInput(destination: "Hawaii", fromDate: "2026-07-10", destinationCountry: "United States", activityCategories: [], id: nil)
        let p = TripProfileBuilder.build(input)
        #expect(p.beach == true)
        #expect(p.hot == true)
        #expect(p.cold == false)
        #expect(p.snowy == false)
        #expect(p.ski == false)
    }

    @Test("no destination-name or month guessing: a wintery-sounding city with no real forecast recorded gets no weather flags at all")
    func noStaticSeasonGuessWithoutWeatherTags() {
        // Paris in January used to be guessed cold+snowy purely from its
        // name and the month — exactly the bug class that got a December
        // Lisbon trip (45-63°F, no snow in the real forecast) wrongly
        // tagged "Cold"/"Snowy"/"Windy" with snow boots and a puffer
        // jacket suggested. There's no more city-name/month guessing at
        // all now: no weatherTags means no known weather hazard, not a
        // guessed one.
        let input = TripProfileInput(destination: "Paris", fromDate: "2026-01-15", destinationCountry: "France", activityCategories: [], id: nil)
        let p = TripProfileBuilder.build(input)
        #expect(p.cold == false)
        #expect(p.snowy == false)
        #expect(p.hot == false)
        #expect(p.rainy == false)
        #expect(p.windy == false)
    }

    @Test("real weatherTags are the only source of weather flags, regardless of destination or month")
    func weatherTagsAreSoleWeatherSource() {
        // Same city/month as the old "four-season winter" guess, but now
        // driven entirely by the real forecast captured at trip creation
        // (OpenMeteoClient.fetchWeather/weatherToTags) instead.
        let cold = TripProfileInput(destination: "Paris", fromDate: "2026-01-15", destinationCountry: "France", activityCategories: [], id: nil, weatherTags: ["cold", "snow"])
        let p1 = TripProfileBuilder.build(cold)
        #expect(p1.cold == true)
        #expect(p1.snowy == true)
        #expect(p1.hot == false)

        // Same city/month, but the real forecast says mild — must not
        // fall back to guessing cold/snowy just because it's Paris in
        // January.
        let mild = TripProfileInput(destination: "Paris", fromDate: "2026-01-15", destinationCountry: "France", activityCategories: [], id: nil, weatherTags: ["rain"])
        let p2 = TripProfileBuilder.build(mild)
        #expect(p2.cold == false)
        #expect(p2.snowy == false)
        #expect(p2.rainy == true)
    }

    @Test("ski destination seeds cold/ski directly, but never fabricates snow")
    func skiDestination() {
        let input = TripProfileInput(destination: "Aspen", fromDate: nil, destinationCountry: "United States", activityCategories: [], id: nil)
        let p = TripProfileBuilder.build(input)
        #expect(p.ski == true)
        #expect(p.cold == true)
        // `snowy` is reserved for real snow in the forecast. A ski destination
        // implies cold-weather gear, not a snow forecast — otherwise a
        // ski-themed trip gets Snowy Weather items with no snow anywhere.
        #expect(p.snowy == false)
    }

    @Test("Beach activity chip escalates hot even for a non-beach destination")
    func beachActivityEscalatesHot() {
        let input = TripProfileInput(destination: "Berlin", fromDate: "2026-01-10", destinationCountry: "Germany", activityCategories: ["Beach"], id: nil)
        let p = TripProfileBuilder.build(input)
        #expect(p.beach == true)
        #expect(p.hot == true) // the Beach activity chip forces hot regardless of destination/month
    }

    @Test("Snow Sports activity chip sets ski and cold, but not snowy")
    func snowSportsActivityEscalates() {
        let input = TripProfileInput(destination: "Generic Town", fromDate: "2026-07-10", destinationCountry: "United States", activityCategories: ["Snow Sports"], id: nil)
        let p = TripProfileBuilder.build(input)
        #expect(p.ski == true)
        #expect(p.cold == true)
        #expect(p.snowy == false)
    }

    @Test("snow in the forecast implies cold, but cold never implies snow")
    func snowImpliesCold() {
        let snowing = TripProfileInput(destination: "Oslo", fromDate: "2027-01-10", destinationCountry: "Norway", activityCategories: [], id: nil, weatherTags: ["snow"])
        let p = TripProfileBuilder.build(snowing)
        #expect(p.snowy == true)
        #expect(p.cold == true)   // Cold Weather items test `cold` alone and still fire here.

        let justCold = TripProfileInput(destination: "Lisbon", fromDate: "2026-12-10", destinationCountry: "Portugal", activityCategories: [], id: nil, weatherTags: ["cold", "rain"])
        let q = TripProfileBuilder.build(justCold)
        #expect(q.cold == true)
        #expect(q.snowy == false) // no snow boots / hand warmers on a rain-only trip.
    }

    @Test("US destinationCountry means not international")
    func domesticTrip() {
        let input = TripProfileInput(destination: "Chicago", fromDate: "2026-07-01", destinationCountry: "United States", activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(input).isInternational == false)
    }

    @Test("non-US destinationCountry means international")
    func internationalTrip() {
        let input = TripProfileInput(destination: "Rome", fromDate: "2026-07-01", destinationCountry: "Italy", activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(input).isInternational == true)
    }

    @Test("unknown destinationCountry defaults to international")
    func unknownCountryDefaultsInternational() {
        let input = TripProfileInput(destination: "Somewhere", fromDate: "2026-07-01", destinationCountry: nil, activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(input).isInternational == true)
    }

    @Test("springAllergy true for March through May, false outside it", arguments: [
        (3, true), (4, true), (5, true), (2, false), (6, false)
    ])
    func springAllergyMonths(month: Int, expected: Bool) {
        let dateString = String(format: "2026-%02d-15", month)
        let input = TripProfileInput(destination: "Nowhere", fromDate: dateString, destinationCountry: "United States", activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(input).springAllergy == expected)
    }

    @Test("fromDate month is parsed by string slice, immune to timezone-shifting Date parsing bugs")
    func monthParsedByStringSlice() {
        // If this were parsed via `Date(from:)` + a UTC calendar in a
        // timezone behind UTC, "2026-03-01" could shift to February.
        let input = TripProfileInput(destination: "Nowhere", fromDate: "2026-03-01", destinationCountry: "United States", activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(input).springAllergy == true)
    }

    @Test("live weather override upgrades flags on top of (never clearing) the real-forecast weatherTags")
    func liveWeatherOverride() {
        let input = TripProfileInput(destination: "Hawaii", fromDate: "2026-01-10", destinationCountry: "United States", activityCategories: [], id: nil)
        let live = LiveWeatherFlags(hot: false, cold: true, snowy: false, rainy: true, windy: false)
        let p = TripProfileBuilder.build(input, liveWeather: live)
        #expect(p.cold == true)
        #expect(p.rainy == true)
        #expect(p.windy == true) // windy is forced true whenever rainy live flag is true
    }

    @Test("sarong destination flag only set for the sarong destinations list")
    func sarongDestination() {
        let bali = TripProfileInput(destination: "Bali", fromDate: "2026-07-01", destinationCountry: "Indonesia", activityCategories: [], id: nil)
        let paris = TripProfileInput(destination: "Paris", fromDate: "2026-07-01", destinationCountry: "France", activityCategories: [], id: nil)
        #expect(TripProfileBuilder.build(bali).sarongDest == true)
        #expect(TripProfileBuilder.build(paris).sarongDest == false)
    }
}
