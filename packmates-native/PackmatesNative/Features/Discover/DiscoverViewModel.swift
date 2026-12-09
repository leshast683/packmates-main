import Foundation
import Supabase

@MainActor
@Observable
final class DiscoverViewModel {
    let destinations = DiscoverContentLoader.destinations
    let sharedTrips = DiscoverContentLoader.sharedTrips
    private(set) var travelers: [CommunityTraveler] = DiscoverContentLoader.demoTravelers
    private(set) var followedKeys: Set<String> = []
    var isLoading = true

    private let discoverRepository = DiscoverRepository()
    private var userId: UUID?

    /// Real opted-in travelers are prepended to the demo ones, matching
    /// `travelersStrip.insertBefore(..., travelersStrip.firstChild)`.
    func load() async {
        isLoading = true
        defer { isLoading = false }
        userId = try? await supabase.auth.session.user.id

        let real = await discoverRepository.fetchRealTravelers()
        travelers = real + DiscoverContentLoader.demoTravelers

        if let userId {
            var keys: Set<String> = []
            for traveler in travelers where await discoverRepository.isFollowing(userId: userId, followKey: traveler.followKey) {
                keys.insert(traveler.followKey)
            }
            followedKeys = keys
        }
    }

    func isFollowing(_ traveler: CommunityTraveler) -> Bool {
        followedKeys.contains(traveler.followKey)
    }

    func toggleFollow(_ traveler: CommunityTraveler) {
        guard let userId else { return }
        let key = traveler.followKey
        let nowFollowing = !followedKeys.contains(key)
        if nowFollowing { followedKeys.insert(key) } else { followedKeys.remove(key) }
        Task {
            await discoverRepository.setFollowing(userId: userId, followKey: key, following: nowFollowing)
            NotificationCenter.default.post(name: .packmatesDidChange, object: nil)
        }
    }
}
