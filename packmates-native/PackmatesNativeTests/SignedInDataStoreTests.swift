import Testing
@testable import PackmatesNative
import Foundation

/// Sign-out used to clear the session and nothing else. These pin down
/// what it has to clear, because the failure mode is one account seeing
/// another account's data on a shared device — and nothing on screen
/// would say so.
@MainActor
@Suite("Sign-out clears the device", .serialized)
struct SignedInDataStoreTests {
    private func seedEverything(userA: UUID, tripId: String) {
        ProfileGenderCache.userId = userA
        ProfileGenderCache.gender = "female"
        PackingStateRepository.cached[PackingStateRepository.cacheKey(tripId: tripId, userId: userA)] =
            PackingState(itemState: ["Clothing::Dress": ItemState(packed: true, qty: 2)],
                         dismissed: [], customItems: [:], finished: false)
        LastTripStore.set(tripId, userId: userA)
        LiveWeatherStore.set(LiveWeatherFlags(rainy: true), tripId: tripId)
        SuggestedTotalStore.set(total: 92, packed: 11, tripId: tripId)
        UserDefaults.standard.set("female", forKey: "pm_trip_shared_\(tripId)")
    }

    @Test("the previous account's packing state cannot seed the next one's list")
    func clearsTheCachesThatSeedAList() {
        let userA = UUID()
        let tripId = "signout-test-\(UUID().uuidString)"
        seedEverything(userA: userA, tripId: tripId)

        // Exactly what PackingListViewModel.init reads to decide whether it
        // can skip its spinner and render immediately.
        #expect(ProfileGenderCache.userId != nil)
        #expect(PackingStateRepository.cached[PackingStateRepository.cacheKey(tripId: tripId, userId: userA)] != nil)

        SignedInDataStore.clearAll()

        #expect(ProfileGenderCache.userId == nil)
        #expect(ProfileGenderCache.gender == nil)
        #expect(PackingStateRepository.cached.isEmpty)
    }

    @Test("no per-user or per-trip defaults survive")
    func clearsLocalDefaults() {
        let userA = UUID()
        let tripId = "signout-test-\(UUID().uuidString)"
        seedEverything(userA: userA, tripId: tripId)

        #expect(LastTripStore.get(userId: userA) == tripId)
        #expect(LiveWeatherStore.get(tripId: tripId) != nil)
        #expect(SuggestedTotalStore.get(tripId: tripId) == 92)
        #expect(SuggestedTotalStore.getPacked(tripId: tripId) == 11)

        SignedInDataStore.clearAll()

        #expect(LastTripStore.get(userId: userA) == nil)
        #expect(LiveWeatherStore.get(tripId: tripId) == nil)
        #expect(SuggestedTotalStore.get(tripId: tripId) == nil)
        #expect(SuggestedTotalStore.getPacked(tripId: tripId) == nil)
        #expect(UserDefaults.standard.string(forKey: "pm_trip_shared_\(tripId)") == nil)
    }

    /// The guard against this regressing by halves: a new per-user key
    /// added somewhere else and not added to the prefix list.
    @Test("nothing with a Packmates per-user prefix is left behind")
    func leavesNoPmKeysBehind() {
        seedEverything(userA: UUID(), tripId: "signout-test-\(UUID().uuidString)")
        SignedInDataStore.clearAll()

        let prefixes = ["pm_last_trip_", "pm_trip_shared_", "pm_wx_live_", "pm_pack_total_"]
        let leftovers = UserDefaults.standard.dictionaryRepresentation().keys
            .filter { key in prefixes.contains(where: key.hasPrefix) }
        #expect(leftovers.isEmpty, "left behind: \(leftovers.sorted())")
    }

    @Test("clearing twice, or with nothing stored, is harmless")
    func isIdempotent() {
        SignedInDataStore.clearAll()
        SignedInDataStore.clearAll()
        #expect(ProfileGenderCache.userId == nil)
    }
}
