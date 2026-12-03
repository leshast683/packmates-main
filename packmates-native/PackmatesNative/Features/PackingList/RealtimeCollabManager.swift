import Foundation
import Supabase
import RealtimeV2

/// Port of packing-list.js's initRealtimeCollab() — combines Broadcast
/// (did someone just pack something), postgres_changes (kept as a
/// harmless fallback), and Presence (is anyone else actually looking at
/// this list right now) on one channel per trip. The web app's
/// same-device cross-tab BroadcastChannel layer is correctly NOT ported
/// — there's no multi-tab concept in a native app.
///
/// Why Broadcast and not just postgres_changes: packing_state's RLS
/// (migrations 0004/0006/0009) grants a SELECT only where
/// auth.uid() = user_id — a deliberate, correct restriction for ad hoc
/// queries — and Supabase Realtime enforces that exact same RLS for
/// postgres_changes delivery. So a trip member's client was never
/// actually receiving another member's row changes at all, even though
/// both were genuinely in trip_members together — confirmed live with
/// two accounts showing different packed status for the same trip.
/// Broadcast messages aren't gated by any table's RLS (they're messages
/// sent to whoever's subscribed to the channel, not a row read), so
/// it's what's actually relied on to reach another trip member live —
/// see web's packing-list.js _mergeRemoteItemState for the matching fix.
@MainActor
@Observable
final class RealtimeCollabManager {
    struct PresencePeer: Codable, Sendable, Equatable {
        let userId: String
        let name: String
    }

    private struct PackUpdatePayload: Codable, Sendable {
        let userId: String
        let itemState: [String: ItemState]
    }

    private(set) var othersPresent: [PresencePeer] = []
    private var presentByUserId: [String: PresencePeer] = [:]
    private var channel: RealtimeChannelV2?
    private var subscriptions: [RealtimeSubscription] = []
    private var myKey: String?

    /// `onRemoteItemStateChange` is called with the remote item_state map
    /// whenever another user's device writes a change — never our own
    /// write echoing back (filtered by user id, matching the web app).
    func start(tripId: String, myUserId: UUID, myName: String, onRemoteItemStateChange: @escaping @Sendable ([String: ItemState]) -> Void) async {
        let myKey = myUserId.uuidString
        self.myKey = myKey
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
        // Kept as a harmless fallback alongside Broadcast below in case a
        // future project setting changes what Realtime RLS actually does.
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

        let broadcastSub = channel.onBroadcast(event: "pack_update") { json in
            guard let payload = try? json.decode(as: PackUpdatePayload.self), payload.userId != myKey else { return }
            onRemoteItemStateChange(payload.itemState)
        }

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

        subscriptions = [postgresSub, broadcastSub, presenceSub]
        try? await channel.subscribeWithError()
        try? await channel.track(PresencePeer(userId: myKey, name: myName))
        self.channel = channel
    }

    /// Called whenever itemState changes (PackingListViewModel's save())
    /// so other trip members pick it up live — see the type-level comment
    /// above for why this, not postgres_changes, is what's actually relied
    /// on to reach them.
    func broadcastPackUpdate(itemState: [String: ItemState]) async {
        guard let channel, let myKey else { return }
        try? await channel.broadcast(event: "pack_update", message: PackUpdatePayload(userId: myKey, itemState: itemState))
    }

    func stop() async {
        subscriptions = []
        if let channel {
            await supabase.removeChannel(channel)
        }
        channel = nil
        myKey = nil
        presentByUserId = [:]
        othersPresent = []
    }
}
