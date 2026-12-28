import Foundation

/// Everything this app keeps on the device about whoever is signed in, and
/// the one place that wipes it.
///
/// Signing out used to mean exactly one thing: `supabase.auth.signOut()`.
/// The session went, and every other trace of the person stayed —
/// including two `static` caches that outlive a sign-out because they
/// outlive everything short of the process:
///
///   `ProfileGenderCache.userId/.gender` and
///   `PackingStateRepository.cached`.
///
/// `PackingListViewModel.init` seeds a list from exactly that pair. So
/// after A signed out and B signed in on the same device without the app
/// being killed in between, B opening a trip they share with A read
/// `ProfileGenderCache.userId` — still A — looked A's state up under A's
/// own cache key, and rendered B's screen from A's packing state and A's
/// gender. One device, two accounts, one person's data on the other
/// person's screen.
///
/// The UserDefaults keys below leak less (a trip id, a list gender, an
/// item count, cached weather booleans) but there is no reason for any of
/// them to survive the account they were written for.
enum SignedInDataStore {
    /// Every per-user / per-trip key this app writes, by prefix. Kept here
    /// rather than next to each writer so that "what does sign-out clear?"
    /// has a single answer that can be read in one go — a key added
    /// elsewhere and forgotten here is the way this bug comes back.
    private static let userDefaultsPrefixes = [
        "pm_last_trip_",      // LastTripStore
        "pm_trip_shared_",    // PackingListViewModel's resolved list gender
        "pm_wx_live_",        // LiveWeatherStore
        "pm_pack_total_",     // SuggestedTotalStore
        "pm_pack_packed_",    // SuggestedTotalStore
        "pm_last_badge_tier_", // BadgeLevelUpTracker
    ]

    /// Called on sign-out, before anything else can read a stale value.
    @MainActor
    static func clearAll() {
        ProfileGenderCache.userId = nil
        ProfileGenderCache.gender = nil
        PackingStateRepository.cached.removeAll()

        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys
        where userDefaultsPrefixes.contains(where: key.hasPrefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
