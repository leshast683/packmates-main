import Foundation
import Supabase
import RealtimeV2

/// Port of packing-list.js's initRealtimeCollab() — combines
/// postgres_changes (did someone just pack something) with Presence (is
/// anyone else actually looking at this list right now) on one channel per
/// trip. The web app's same-device cross-tab BroadcastChannel layer is
/// correctly NOT ported — there's no multi-tab concept in a native app.
@MainActor
@Observable
final class RealtimeCollabManager {
    struct PresencePeer: Codable, Sendable, Equatable {
        let userId: String
        let name: String
    }

    private(set) var othersPresent: [PresencePeer] = []
    private var presentByUserId: [String: PresencePeer] = [:]
    private var channel: RealtimeChannelV2?
    private var subscriptions: [RealtimeSubscription] = []

    /// `onRemoteItemStateChange` is called with the remote item_state map
    /// whenever another user's device writes a change — never our own
    /// write echoing back (filtered by user id, matching the web app).
    func start(tripId: String, myUserId: UUID, myName: String, onRemoteItemStateChange: @escaping @Sendable ([String: ItemState]) -> Void) async {
        let myKey = myUserId.uuidString
        let channel = supabase.channel("packing-state-\(tripId)") { config in
            config.presence.key = myKey
        }

        struct PackingStateRow: Decodable {
            let userId: UUID
            let itemState: [String: ItemState]
            enum CodingKeys: String, CodingKey {
                case userId = "user_id"
                case itemState = "item_state"
            }
        }

        // payload.new in the JS version — only INSERT/UPDATE carry a "new"
        // record; a DELETE has nothing analogous to merge, same as there.
        let postgresCallback: @Sendable (RealtimeV2.AnyAction) -> Void = { action in
            let row: PackingStateRow?
            switch action {
            case .insert(let insert):
                row = try? insert.decodeRecord(as: PackingStateRow.self, decoder: JSONDecoder())
            case .update(let update):
                row = try? update.decodeRecord(as: PackingStateRow.self, decoder: JSONDecoder())
            case .delete:
                row = nil
            }
            guard let row, row.userId != myUserId else { return }
            onRemoteItemStateChange(row.itemState)
        }
        let postgresSub = channel.onPostgresChange(
            RealtimeV2.AnyAction.self,
            schema: "public",
            table: "packing_state",
            filter: "trip_id=eq.\(tripId)",
            select: nil,
            callback: postgresCallback
        )

        let presenceSub = channel.onPresenceChange { [weak self] action in
            Task { @MainActor [weak self] in
                guard let self else { return }
                for peer in (try? action.decodeJoins(as: PresencePeer.self)) ?? [] where peer.userId != myKey {
                    self.presentByUserId[peer.userId] = peer
                }
                for peer in (try? action.decodeLeaves(as: PresencePeer.self)) ?? [] {
                    self.presentByUserId.removeValue(forKey: peer.userId)
                }
                self.othersPresent = Array(self.presentByUserId.values)
            }
        }

        subscriptions = [postgresSub, presenceSub]
        try? await channel.subscribeWithError()
        try? await channel.track(PresencePeer(userId: myKey, name: myName))
        self.channel = channel
    }

    func stop() async {
        subscriptions = []
        if let channel {
            await supabase.removeChannel(channel)
        }
        channel = nil
        presentByUserId = [:]
        othersPresent = []
    }
}
