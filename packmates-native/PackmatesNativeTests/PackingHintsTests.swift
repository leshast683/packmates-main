import Testing
@testable import PackmatesNative

/// The inputs hash is written by the SERVER (running hintsInputsHash() in
/// lib/packing-items.js) and compared on the CLIENT. If the two
/// implementations disagree the app doesn't error — it just silently marks
/// every trip's hints permanently stale, and the user sees a "trip changed"
/// refresh prompt forever.
///
/// So these expectations aren't hand-written: each one is the literal output
/// of the real JS for the same trip, generated with
///
///     node -e "console.log(require('./lib/packing-items.js').hintsInputsHash({...}))"
///
/// Regenerate them the same way if the hash input ever changes.
@Suite("Packing hints inputs hash")
struct PackingHintsTests {

    private func trip(
        destination: String, country: String?, from: String?, to: String?,
        travelers: Int, activities: [String], weather: [String]
    ) -> Trip {
        Trip(
            id: "t", name: nil, destination: destination, destinationLang: nil,
            destinationCountry: country, fromDate: from, toDate: to,
            travelers: travelers, activityCategories: activities, activities: [],
            notes: nil, airline: nil, inviteCode: nil, weatherTags: weather,
            createdAt: nil, ownerEmail: nil, imageUrl: nil
        )
    }

    @Test("matches the JS hash for a typical trip")
    func typicalTrip() {
        let t = trip(destination: "Lisbon", country: "Portugal",
                     from: "2027-03-01", to: "2027-03-05", travelers: 2,
                     activities: ["City Sightseeing"], weather: ["rain"])
        #expect(PackingListEngine.hintsInputsHash(trip: t) == "1ivjd1d")
    }

    @Test("matches the JS hash when every optional field is empty")
    func emptyTrip() {
        let t = trip(destination: "", country: nil, from: nil, to: nil,
                     travelers: 1, activities: [], weather: [])
        #expect(PackingListEngine.hintsInputsHash(trip: t) == "174ewic")
    }

    @Test("matches the JS hash with multiple activities and weather tags")
    func multipleTags() {
        let t = trip(destination: "Tokyo", country: "Japan",
                     from: "2027-08-01", to: "2027-08-10", travelers: 3,
                     activities: ["Hiking", "Beach"], weather: ["warm", "rain"])
        #expect(PackingListEngine.hintsInputsHash(trip: t) == "3b7jj2")
    }

    @Test("lower-cases and trims the destination the same way JS does")
    func caseAndWhitespace() {
        // Non-ASCII in the destination, so this also pins the UTF-16 handling
        // for a character that is one scalar but encodes differently than
        // ASCII — a plain .unicodeScalars port would still pass here.
        let t = trip(destination: "  SÃO PAULO ", country: "Brazil",
                     from: "2027-01-02", to: "2027-01-03", travelers: 1,
                     activities: [], weather: [])
        #expect(PackingListEngine.hintsInputsHash(trip: t) == "1rr1rk3")
    }

    @Test("matches JS for a destination containing a non-BMP character")
    func emojiDestination() {
        // The real reason the port uses .utf16 rather than .unicodeScalars:
        // JS charCodeAt yields UTF-16 code units, so a flag emoji is four
        // units to JS and two scalars to Swift. A .unicodeScalars port
        // passes every other test here and fails exactly this one.
        let t = trip(destination: "Reykjavík 🇮🇸", country: "Iceland",
                     from: "2027-02-01", to: "2027-02-04", travelers: 4,
                     activities: ["Snow Sports"], weather: ["snow"])
        #expect(PackingListEngine.hintsInputsHash(trip: t) == "1n30zzh")
    }

    @Test("activity and weather order doesn't change the hash")
    func orderIndependent() {
        // Both sides sort before joining; without that, reordering chips in
        // the UI would mark a trip's hints stale for no reason.
        let a = trip(destination: "Tokyo", country: "Japan",
                     from: "2027-08-01", to: "2027-08-10", travelers: 3,
                     activities: ["Hiking", "Beach"], weather: ["warm", "rain"])
        let b = trip(destination: "Tokyo", country: "Japan",
                     from: "2027-08-01", to: "2027-08-10", travelers: 3,
                     activities: ["Beach", "Hiking"], weather: ["rain", "warm"])
        #expect(PackingListEngine.hintsInputsHash(trip: a) == PackingListEngine.hintsInputsHash(trip: b))
    }

    @Test("editing the trip changes the hash")
    func editChangesHash() {
        let before = trip(destination: "Lisbon", country: "Portugal",
                          from: "2027-03-01", to: "2027-03-05", travelers: 2,
                          activities: ["City Sightseeing"], weather: ["rain"])
        let after = trip(destination: "Lisbon", country: "Portugal",
                         from: "2027-03-01", to: "2027-03-12", travelers: 2,
                         activities: ["City Sightseeing"], weather: ["rain"])
        #expect(PackingListEngine.hintsInputsHash(trip: before) != PackingListEngine.hintsInputsHash(trip: after))
    }
}

@Suite("AI hint category")
struct AIHintCategoryTests {
    @Test("sentinel matches web's AI_HINT_CATEGORY and isn't a real category")
    func sentinel() {
        #expect(PackingListEngine.aiHintCategory == "__ai__")
        #expect(PackingCategory.aiSuggested.rawValue == "__ai__")
        // ItemDatabase must have no entry for it — it's a display bucket, not
        // a catalogue category, and anything iterating the real DB must skip it.
        #expect(!ItemDatabase.all.contains { $0.0 == .aiSuggested })
        #expect(!ItemDatabase.all.contains { $0.0 == .aiMaybe })
        #expect(PackingCategory.aiMaybe.rawValue == "__maybe__")
    }

    @Test("never offered as a category the user can file a custom item under")
    func notUserSelectable() {
        #expect(!PackingCategory.userSelectable.contains(.aiSuggested))
        #expect(!PackingCategory.userSelectable.contains(.aiMaybe))
        #expect(PackingCategory.userSelectable.count == PackingCategory.allCases.count - 2)
    }
}
