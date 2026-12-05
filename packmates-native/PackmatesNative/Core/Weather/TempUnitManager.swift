import Foundation
import Observation

/// App-wide °F/°C display preference, mirroring lib/i18n.js's
/// getTempUnit()/setTempUnit()/formatTemp().
///
/// Every weather fetch in this app requests Fahrenheit from Open-Meteo and
/// caches/stores that raw °F number, so there's one unit of truth
/// everywhere else (packing-suggestion thresholds, weather-change
/// detection, push copy) — this converts for *display only*, exactly like
/// the web app. Independent of language (a Ukrainian user may still prefer
/// °F), so it's its own stored field rather than derived from the locale.
@MainActor
@Observable
final class TempUnitManager {
    static let shared = TempUnitManager()

    private static let storageKey = "pm_temp_unit"

    /// Cached in UserDefaults on every change so the right unit is used
    /// immediately on next launch, before the profile (the real source of
    /// truth) has loaded over the network. Defaults to "F", matching web.
    var currentUnit: String {
        didSet {
            guard oldValue != currentUnit else { return }
            UserDefaults.standard.set(currentUnit, forKey: Self.storageKey)
        }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.storageKey)
        currentUnit = (saved == "C" || saved == "F") ? saved! : "F"
    }

    func selectUnit(_ unit: String) {
        guard unit == "C" || unit == "F" else { return }
        currentUnit = unit
    }

    /// Port of web's formatTemp(): rounds at display time, after the unit
    /// conversion. `withUnit: false` yields the bare "63°" form the compact
    /// forecast cells use.
    func formatTemp(_ fahrenheit: Int, withUnit: Bool = true) -> String {
        let value = currentUnit == "C" ? Int((Double(fahrenheit) - 32) * 5 / 9) : fahrenheit
        return withUnit ? "\(value)°\(currentUnit)" : "\(value)°"
    }
}
