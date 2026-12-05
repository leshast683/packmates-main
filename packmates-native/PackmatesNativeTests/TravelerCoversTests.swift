import Testing
import UIKit
@testable import PackmatesNative

/// A traveler must get the SAME banner on the website and in the app.
/// Nothing enforces that at runtime — the two implementations just have to
/// agree — and a divergence is invisible rather than loud: no crash, no
/// error, just the same person wearing a different photo depending on which
/// client you opened them from.
///
/// So these expectations aren't hand-computed. Each is the literal output of
/// lib/traveler-covers.js for the same key:
///
///     node -e "console.log(require('./lib/traveler-covers.js').travelerCoverIndex('SM'))"
///
/// Regenerate them the same way if the count or the hash ever changes.
@Suite("Traveler cover selection")
struct TravelerCoversTests {

    @Test("count matches lib/traveler-covers.js")
    func countInSync() {
        // Bumped by scripts/add-traveler-covers.js in both files at once; if
        // this ever fails, one of the two writes didn't land.
        #expect(TravelerCovers.count == 21)
    }

    @Test("matches the JS index for demo traveler avatar codes")
    func demoTravelers() {
        #expect(TravelerCovers.index(for: "SM") == 18)
        #expect(TravelerCovers.index(for: "JR") == 4)
        #expect(TravelerCovers.index(for: "CV") == 20)
        #expect(TravelerCovers.index(for: "EL") == 11)
    }

    @Test("matches the JS index for a real user's UUID")
    func realTraveler() {
        #expect(TravelerCovers.index(for: "a7f3e2c1-0b4d-4e8a-9c2f-1234567890ab") == 1)
    }

    @Test("matches the JS index for an empty key")
    func emptyKey() {
        // followKey is never empty in practice, but a hash that disagreed on
        // the trivial input would disagree everywhere.
        #expect(TravelerCovers.index(for: "") == 5)
    }

    @Test("matches the JS index for a non-BMP key")
    func nonBMPKey() {
        // The reason this uses .utf16 and not .unicodeScalars: JS charCodeAt
        // yields UTF-16 code units, so a flag emoji is four units to JS and
        // two scalars to Swift. A .unicodeScalars port passes every other
        // test here and fails exactly this one.
        #expect(TravelerCovers.index(for: "Reykjavík 🇮🇸") == 2)
        #expect(TravelerCovers.index(for: "Simon Mitchell") == 17)
    }

    @Test("always lands inside the bundled range")
    func alwaysInRange() {
        for i in 0..<2000 {
            let idx = TravelerCovers.index(for: "user-\(i)")
            #expect(idx >= 0 && idx < TravelerCovers.count)
        }
    }

    @Test("the same traveler always gets the same cover")
    func stable() {
        // The whole point of hashing an identity instead of using a list
        // position: a real traveler's index used to shift with however many
        // other people were discoverable that day.
        #expect(TravelerCovers.index(for: "SM") == TravelerCovers.index(for: "SM"))
        #expect(TravelerCovers.assetName(for: "SM") == "traveler_cover_19")
    }

    @Test("every cover the chooser can return is actually bundled")
    func allCoversBundled() {
        // Guards the half-done case the add script exists to prevent: a count
        // bumped past the imagesets that were written, which shows a gradient
        // for exactly the travelers who hash onto the missing numbers.
        for i in 1...TravelerCovers.count {
            #expect(UIImage(named: "traveler_cover_\(i)") != nil,
                    "traveler_cover_\(i) is missing from Assets.xcassets")
        }
    }
}
