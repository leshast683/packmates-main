import Foundation
import Supabase

/// Port of auth.js's `DB` object's trip-related methods
/// (saveTrip/deleteTrip/syncTrips/previewTripByCode/joinTripByCode).
/// RLS lets any trip member read, but only the creator write — enforced
/// server-side, not duplicated here.
actor TripRepository {
    private let syncGuard = SyncGuard<String>()

    /// Wire shape for writes — mirrors auth.js's `_tripRow()` exactly:
    /// only id/user_id/invite_code/created_at/data are ever written. The
    /// schema's other individual columns (destination, from_date, etc.)
    /// are vestigial; preview_trip_by_code reads straight from `data`.
    private struct TripRow: Encodable {
        let id: String
        let userId: UUID
        let inviteCode: String
        let createdAt: String
        let data: Trip

        enum CodingKeys: String, CodingKey {
            case id
            case userId = "user_id"
            case inviteCode = "invite_code"
            case createdAt = "created_at"
            case data
        }
    }

    private struct TripSelectRow: Decodable {
        let userId: UUID
        let data: Trip

        enum CodingKeys: String, CodingKey {
            case userId = "user_id"
            case data
        }
    }

    private struct IdRow: Decodable {
        let id: String
    }

    /// Any trip the caller is a member of (owned or joined) — RLS handles
    /// the filtering via is_trip_member(), no explicit user_id filter
    /// needed (matching auth.js's syncTrips() comment on this exact point).
    func fetchTrips() async throws -> [OwnedTrip] {
        let rows: [TripSelectRow] = try await supabase
            .from("trips")
            .select("user_id,data")
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.map { OwnedTrip(trip: $0.data, ownerId: $0.userId) }
    }

    /// Genuinely awaited (not fire-and-forget) — a real failure (network,
    /// RLS, a validation constraint) should surface to the caller instead
    /// of silently vanishing while the UI proceeds as if it worked.
    func saveTrip(_ trip: Trip, ownerId: UUID) async throws {
        await syncGuard.markDirty(trip.id)
        let row = TripRow(
            id: trip.id,
            userId: ownerId,
            inviteCode: trip.inviteCode ?? trip.id,
            createdAt: trip.createdAt ?? ISO8601DateFormatter().string(from: Date()),
            data: trip
        )
        try await supabase
            .from("trips")
            .upsert(row, onConflict: "id")
            .execute()
        await syncGuard.clear(trip.id)
    }

    /// Returns true if the caller owned (and therefore actually deleted)
    /// the trip row — false means they were a member, and "delete" means
    /// "leave" for them instead (their own trip_members + packing_state
    /// rows are removed, the trip itself stays intact for everyone else).
    @discardableResult
    func deleteOrLeaveTrip(_ tripId: String, currentUserId: UUID) async throws -> Bool {
        await syncGuard.markDirty(tripId)
        defer { Task { await syncGuard.clear(tripId) } }

        let deletedRows: [IdRow] = try await supabase
            .from("trips")
            .delete()
            .eq("id", value: tripId)
            .select("id")
            .execute()
            .value

        let wasOwner = !deletedRows.isEmpty
        if !wasOwner {
            try await supabase
                .from("trip_members")
                .delete()
                .eq("trip_id", value: tripId)
                .eq("user_id", value: currentUserId)
                .execute()
        }
        try await supabase
            .from("packing_state")
            .delete()
            .eq("trip_id", value: tripId)
            .eq("user_id", value: currentUserId)
            .execute()

        return wasOwner
    }

    struct TripPreview: Decodable, Sendable {
        let destination: String
        let fromDate: String?
        let toDate: String?
        let travelers: Int?
    }

    /// Read-only preview by invite code, safe to call before joining.
    func previewTrip(byCode inviteCode: String) async throws -> TripPreview? {
        struct Params: Encodable { let pInviteCode: String
            enum CodingKeys: String, CodingKey { case pInviteCode = "p_invite_code" }
        }
        let rows: [TripPreview] = try await supabase
            .rpc("preview_trip_by_code", params: Params(pInviteCode: inviteCode))
            .execute()
            .value
        return rows.first
    }

    /// Adds the caller as a member server-side and returns the full trip.
    func joinTrip(byCode inviteCode: String) async throws -> OwnedTrip {
        struct Params: Encodable { let pInviteCode: String
            enum CodingKeys: String, CodingKey { case pInviteCode = "p_invite_code" }
        }
        let row: TripSelectRow = try await supabase
            .rpc("join_trip_by_code", params: Params(pInviteCode: inviteCode))
            .single()
            .execute()
            .value
        return OwnedTrip(trip: row.data, ownerId: row.userId)
    }

    struct TripMember: Decodable, Sendable, Identifiable {
        let userId: UUID
        let name: String?
        /// Optional on purpose. get_trip_member_profiles only started
        /// returning it in 20261209000001, and a member may never have set
        /// one — in both cases this decodes as nil and the caller falls
        /// back to the old both-genders union rather than guessing.
        let gender: String?
        /// "owner" or "member". The RPC has always returned it; nothing
        /// native decoded it until member management needed to know who is
        /// allowed to remove whom.
        let role: String?
        let avatar: String?
        var id: UUID { userId }
        var isOwner: Bool { role == "owner" }
        enum CodingKeys: String, CodingKey { case userId = "user_id", name, gender, role, avatar }
    }

    /// Real trip-mates (name only) — same `get_trip_member_profiles` RPC
    /// auth.js's `DB.getTripMembers` calls, since packing_state/trips RLS
    /// never lets a caller see another member's row directly.
    func fetchTripMembers(tripId: String) async throws -> [TripMember] {
        struct Params: Encodable { let pTripId: String
            enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id" }
        }
        return try await supabase
            .rpc("get_trip_member_profiles", params: Params(pTripId: tripId))
            .execute()
            .value
    }

    struct Packmate: Decodable, Sendable, Identifiable {
        let userId: UUID
        let name: String?
        let avatar: String?
        let sharedTripCount: Int
        var id: UUID { userId }
        enum CodingKeys: String, CodingKey { case userId = "user_id", name, avatar, sharedTripCount = "shared_trip_count" }
    }

    /// Port of profile.html's `_loadRealPackmates()` — everyone you've
    /// actually shared a trip with, via the same `get_my_packmates` RPC
    /// (ordered server-side by shared_trip_count desc, then name).
    func fetchMyPackmates() async throws -> [Packmate] {
        try await supabase
            .rpc("get_my_packmates")
            .execute()
            .value
    }

    // MARK: - Member management (owner only)

    /// Adds someone already in the caller's packmates list straight to a
    /// trip, rather than making them go through an invite link. Port of
    /// auth.js's `DB.addPackmateToTrip`.
    ///
    /// Both of these are guarded server-side: the RPCs check that the
    /// caller owns the trip, so the owner-only UI is a courtesy, not the
    /// control.
    func addPackmate(tripId: String, userId: UUID) async throws {
        struct Params: Encodable {
            let pTripId: String
            let pUserId: UUID
            enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id", pUserId = "p_user_id" }
        }
        try await supabase
            .rpc("add_packmate_to_trip", params: Params(pTripId: tripId, pUserId: userId))
            .execute()
    }

    /// Port of auth.js's `DB.removeMember`.
    func removeMember(tripId: String, userId: UUID) async throws {
        struct Params: Encodable {
            let pTripId: String
            let pUserId: UUID
            enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id", pUserId = "p_user_id" }
        }
        try await supabase
            .rpc("remove_trip_member", params: Params(pTripId: tripId, pUserId: userId))
            .execute()
    }
}
