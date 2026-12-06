import UIKit

/// Port of lib/traveler-covers.js — the banner behind a Community
/// Traveler's profile.
///
/// These are preset, bundled photos. They used to be a live Pexels fetch
/// keyed off each traveler's `coverDest`, which meant a network round-trip
/// per traveler opened, a flat gradient until it landed (or forever, on a
/// plane), and a different photo for the same person depending on what
/// Pexels returned that day.
///
/// The count and the index function MUST match lib/traveler-covers.js, or
/// the same traveler shows one banner on the website and a different one in
/// the app. `TravelerCoversTests` pins the choice against values generated
/// by the real JS.
enum TravelerCovers {
    /// Bumped by scripts/add-traveler-covers.js, which writes both the web
    /// files and the `traveler_cover_<N>` imagesets this loads.
    static let count = 24

    /// Which cover a given traveler gets.
    ///
    /// Keyed off the traveler's identity, never their position in a list.
    /// Web's original `idx % length` looked equivalent but wasn't: real
    /// travelers get spliced into the array, so a real user's index — and
    /// therefore their banner — shifted with however many other people were
    /// discoverable that day. Hashing a stable key also means this app can
    /// reproduce web's exact choice without sharing an array order.
    ///
    /// djb2, matching the JS: `.utf16` because charCodeAt yields UTF-16 code
    /// units, and `&*` because JS truncates to 32 bits when `^` coerces.
    static func index(for key: String) -> Int {
        guard count > 0 else { return 0 }
        var h: UInt32 = 5381
        for unit in key.utf16 { h = (h &* 33) ^ UInt32(unit) }
        return Int(h % UInt32(count))
    }

    /// Asset-catalog name for a traveler's cover, or nil if that imageset
    /// isn't bundled (the caller falls back to the traveler's gradient).
    static func assetName(for key: String) -> String {
        "traveler_cover_\(index(for: key) + 1)"
    }

    static func image(for key: String) -> UIImage? {
        UIImage(named: assetName(for: key))
    }
}
