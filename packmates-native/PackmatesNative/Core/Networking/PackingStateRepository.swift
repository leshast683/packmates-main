import Foundation
import Supabase

/// Port of auth.js's `DB.savePackState`/`syncPackState` — per-user row
/// (unique on trip_id, user_id), debounced 2s writes, and a SyncGuard so a
/// background pull can never clobber a very recent local edit.
actor PackingStateRepository {
    private let syncGuard = SyncGuard<String>()
    private var debouncers: [String: Debouncer] = [:]

    private func debouncer(for tripId: String) -> Debouncer {
        if let existing = debouncers[tripId] { return existing }
        let created = Debouncer(delay: .seconds(2))
        debouncers[tripId] = created
        return created
    }

    private struct SelectRow: Decodable {
        let itemState: [String: ItemState]
        let dismissed: [String]
        let customItems: [String: [String]]
        let finished: Bool?

        enum CodingKeys: String, CodingKey {
            case itemState = "item_state"
            case dismissed
            case customItems = "custom_items"
            case finished
        }
    }

    private struct UpsertRowWithFinished: Encodable {
        let tripId: String
        let userId: UUID
        let itemState: [String: ItemState]
        let dismissed: [String]
        let customItems: [String: [String]]
        let finished: Bool

        enum CodingKeys: String, CodingKey {
            case tripId = "trip_id"
            case userId = "user_id"
            case itemState = "item_state"
            case dismissed
            case customItems = "custom_items"
            case finished
        }
    }

    private struct UpsertRowNoFinished: Encodable {
        let tripId: String
        let userId: UUID
        let itemState: [String: ItemState]
        let dismissed: [String]
        let customItems: [String: [String]]

        enum CodingKeys: String, CodingKey {
            case tripId = "trip_id"
            case userId = "user_id"
            case itemState = "item_state"
            case dismissed
            case customItems = "custom_items"
        }
    }

    /// Last state seen for a trip, so reopening a packing list can render
    /// immediately instead of sitting on a spinner while the same row is
    /// fetched again. @MainActor and plain static because the only reader is
    /// PackingListViewModel's init, which has to be synchronous to decide
    /// whether a spinner is needed at all.
    @MainActor
    static var cached: [String: PackingState] = [:]

    @MainActor
    static func cacheKey(tripId: String, userId: UUID) -> String { "\(tripId)|\(userId.uuidString)" }

    func fetch(tripId: String, userId: UUID) async throws -> PackingState {
        let state = try await fetchUncached(tripId: tripId, userId: userId)
        await MainActor.run { Self.cached[Self.cacheKey(tripId: tripId, userId: userId)] = state }
        return state
    }

    private func fetchUncached(tripId: String, userId: UUID) async throws -> PackingState {
        let rows: [SelectRow] = try await supabase
            .from("packing_state")
            .select("item_state,dismissed,custom_items,finished")
            .eq("trip_id", value: tripId)
            .eq("user_id", value: userId)
            .execute()
            .value
        guard let row = rows.first else { return PackingState() }
        return PackingState(
            itemState: row.itemState,
            dismissed: Set(row.dismissed),
            customItems: row.customItems,
            finished: row.finished ?? false
        )
    }

    /// Debounced (2s) — callers don't need to debounce themselves, matching
    /// the web app's savePackState() exactly.
    func save(tripId: String, userId: UUID, state: PackingState) async {
        await syncGuard.markDirty(tripId)
        /* Seed the cache and announce the change NOW, not after the 2s
           write debounce. The local state is already correct — waiting for
           the server round trip would mean Home's progress ring and
           Profile's level lagged two seconds behind the checkbox, and any
           listener that re-read in the meantime would read the stale row
           back. Everything that mutates packing state funnels through
           here, so this is the one place that has to do it. */
        await MainActor.run {
            Self.cached[Self.cacheKey(tripId: tripId, userId: userId)] = state
            NotificationCenter.default.post(name: .packingStateDidChange, object: nil)
        }
        await debouncer(for: tripId).debounce { [self] in
            await self.persistNow(tripId: tripId, userId: userId, state: state)
        }
    }

    /// Every member's item_state for a shared trip.
    ///
    /// packing_state's RLS only ever grants a SELECT on your own row, so
    /// this is the only way to see what a trip-mate packed. The live
    /// broadcast channel delivers changes while both people happen to be
    /// online at the same moment — which, for two people packing for the
    /// same trip, is almost never. Port of web's
    /// `DB.getTripPackingStates()` (migration 20261202000001).
    ///
    /// Returns item_state only. dismissed/custom_items stay personal list
    /// curation and are deliberately not shared, server-side.
    func fetchTripPackingStates(tripId: String) async -> [(userId: UUID, itemState: [String: ItemState])] {
        struct Row: Decodable {
            let userId: UUID
            let itemState: [String: ItemState]?
            enum CodingKeys: String, CodingKey { case userId = "user_id", itemState = "item_state" }
        }
        struct Params: Encodable {
            let pTripId: String
            enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id" }
        }
        let rows: [Row] = (try? await supabase
            .rpc("get_trip_packing_states", params: Params(pTripId: tripId))
            .execute()
            .value) ?? []
        return rows.map { ($0.userId, $0.itemState ?? [:]) }
    }

    /// Cache-first read, for callers that only need "what does this user's
    /// list look like right now" and are refreshing in response to a local
    /// edit. `fetch` always goes to the network and would hand back the
    /// pre-edit row during the write debounce.
    func currentState(tripId: String, userId: UUID) async -> PackingState? {
        // cacheKey/cached are @MainActor (see their doc comment), so both
        // the key and the lookup have to happen over there.
        if let hit = await MainActor.run(body: {
            Self.cached[Self.cacheKey(tripId: tripId, userId: userId)]
        }) { return hit }
        return try? await fetch(tripId: tripId, userId: userId)
    }

    private func persistNow(tripId: String, userId: UUID, state: PackingState) async {
        let full = UpsertRowWithFinished(
            tripId: tripId, userId: userId,
            itemState: state.itemState, dismissed: Array(state.dismissed),
            customItems: state.customItems, finished: state.finished
        )
        do {
            try await supabase.from("packing_state").upsert(full, onConflict: "trip_id,user_id").execute()
            await syncGuard.clear(tripId)
        } catch {
            // packing_state.finished migration not applied yet on this
            // project — retry without it so item_state/dismissed/
            // custom_items still sync instead of the whole row failing
            // (ported verbatim from auth.js's savePackState()).
            guard String(describing: error).lowercased().contains("finished") else {
                /* Every other failure fell out of here silently — the user's
                   packing changes just never reached the server and nothing
                   said so. Still silent to them, but no longer to us. */
                ErrorLogService.shared.report(error, page: "PackingState.save",
                                              context: ["tripId": tripId])
                return
            }
            let reduced = UpsertRowNoFinished(
                tripId: tripId, userId: userId,
                itemState: state.itemState, dismissed: Array(state.dismissed),
                customItems: state.customItems
            )
            try? await supabase.from("packing_state").upsert(reduced, onConflict: "trip_id,user_id").execute()
            await syncGuard.clear(tripId)
        }
    }
}
