import Foundation
import Supabase
import RealtimeV2

/// Port of notifications.js's `_initRealSocialEvents()`. A single Realtime
/// channel on `trip_members` INSERT/DELETE, distinguishing:
///  1. Someone else joined a trip I'm already on ("X joined your trip")
///  2. I was added to a trip by its owner ("X added you to a trip") —
///     distinguished from my own `join_trip_by_code()` call via `added_by`
///     (self for a voluntary join, the owner's id otherwise)
///  3. I was removed from a trip — silent, no notification (the web app
///     also cleans a stale local trip cache here; this app has no such
///     cache to clean — HomeView just re-fetches from Supabase, and RLS
///     already excludes the now-removed trip).
actor SocialEventsManager {
    private var channel: RealtimeChannelV2?
    private var subscriptions: [RealtimeSubscription] = []
    private let tripRepository = TripRepository()

    private struct TripMemberRow: Decodable {
        let tripId: String
        let userId: UUID
        let addedBy: UUID?
        enum CodingKeys: String, CodingKey {
            case tripId = "trip_id"
            case userId = "user_id"
            case addedBy = "added_by"
        }
    }

    private struct MemberProfile: Decodable {
        let userId: UUID
        let name: String?
        enum CodingKeys: String, CodingKey { case userId = "user_id", name }
    }

    private struct TripMemberParams: Encodable {
        let pTripId: String
        enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id" }
    }

    func start(myUserId: UUID, notificationCenter: NotificationCenterService) async {
        let channel = supabase.channel("trip-members-notify")
        let tripRepository = tripRepository

        let insertSub = channel.onPostgresChange(
            RealtimeV2.InsertAction.self, schema: "public", table: "trip_members"
        ) { action in
            guard let row = try? action.decodeRecord(as: TripMemberRow.self, decoder: JSONDecoder()) else { return }
            Task {
                await Self.handleInsert(row, myUserId: myUserId, notificationCenter: notificationCenter, tripRepository: tripRepository)
            }
        }

        // Only acts on my own removal — silent, matches the web app
        // exactly (the trip just quietly disappears, no notification).
        let deleteSub = channel.onPostgresChange(
            RealtimeV2.DeleteAction.self, schema: "public", table: "trip_members"
        ) { _ in
            // Nothing to do: no local trip cache to clean up (see doc
            // comment above), and no notification fires for this case.
        }

        subscriptions = [insertSub, deleteSub]
        try? await channel.subscribeWithError()
        self.channel = channel
    }

    func stop() async {
        subscriptions = []
        if let channel {
            await supabase.removeChannel(channel)
        }
        channel = nil
    }

    private static func handleInsert(
        _ row: TripMemberRow, myUserId: UUID,
        notificationCenter: NotificationCenterService, tripRepository: TripRepository
    ) async {
        let lang = await MainActor.run { LanguageManager.shared.currentLanguage }
        if row.userId == myUserId {
            // Someone else added me — my own voluntary join has
            // added_by == myUserId (or nil), nothing to announce then.
            guard let addedBy = row.addedBy, addedBy != myUserId else { return }
            let members = (try? await fetchMemberProfiles(tripId: row.tripId)) ?? []
            let adderName = members.first { $0.userId == addedBy }?.name ?? I18n.tr("tripPreview.aPackmate", language: lang)
            let trips = (try? await tripRepository.fetchTrips()) ?? []
            let destination = trips.first { $0.trip.id == row.tripId }?.trip.destination ?? "a trip"
            let text = I18n.tr("notif.default.addedToTrip", ["name": adderName, "destination": destination], language: lang)
            await notificationCenter.pushJoinNotification(text: text, tripName: destination, dedupId: "real_added_\(row.tripId)_\(myUserId)")
            return
        }

        // Someone else joined — only announce if it's actually MY trip.
        let trips = (try? await tripRepository.fetchTrips()) ?? []
        guard let myTrip = trips.first(where: { $0.trip.id == row.tripId }) else { return }
        let members = (try? await fetchMemberProfiles(tripId: row.tripId)) ?? []
        let joinerName = members.first { $0.userId == row.userId }?.name ?? I18n.tr("tripPreview.aPackmate", language: lang)
        let text = I18n.tr("notif.default.joinedYourTrip", ["name": joinerName, "destination": myTrip.trip.destination], language: lang)
        await notificationCenter.pushJoinNotification(text: text, tripName: myTrip.trip.destination, dedupId: "real_join_\(row.tripId)_\(row.userId)")
    }

    private static func fetchMemberProfiles(tripId: String) async throws -> [MemberProfile] {
        try await supabase
            .rpc("get_trip_member_profiles", params: TripMemberParams(pTripId: tripId))
            .execute()
            .value
    }

    // MARK: - Catch-up (_catchUpMissedEvents())

    /// Runs once per app launch: the Realtime listener above only fires
    /// while actively subscribed, so anything that happened while the app
    /// was closed needs to be replayed from a stored cursor. Native has no
    /// local trip cache to reconcile (the web app's second query, cleaning
    /// up trips it's silently no longer a member of, has nothing to port
    /// to — HomeView already re-fetches fresh from Supabase every time).
    func catchUpMissedEvents(myUserId: UUID, notificationCenter: NotificationCenterService) async {
        let lastCheckKey = "pm_notif_lastcheck_\(myUserId.uuidString)"
        let lastCheck = (UserDefaults.standard.string(forKey: lastCheckKey))
            ?? ISO8601DateFormatter().string(from: Date().addingTimeInterval(-7 * 86400))
        let nowISO = ISO8601DateFormatter().string(from: Date())

        struct AddedRow: Decodable {
            let tripId: String
            let addedBy: UUID
            enum CodingKeys: String, CodingKey { case tripId = "trip_id", addedBy = "added_by" }
        }

        let added: [AddedRow] = (try? await supabase
            .from("trip_members")
            .select("trip_id,added_by,joined_at")
            .eq("user_id", value: myUserId)
            .neq("added_by", value: myUserId)
            .gt("joined_at", value: lastCheck)
            .execute()
            .value) ?? []

        let lang = await MainActor.run { LanguageManager.shared.currentLanguage }
        for row in added {
            let members = (try? await Self.fetchMemberProfiles(tripId: row.tripId)) ?? []
            let adderName = members.first { $0.userId == row.addedBy }?.name ?? I18n.tr("tripPreview.aPackmate", language: lang)
            let trips = (try? await tripRepository.fetchTrips()) ?? []
            let destination = trips.first { $0.trip.id == row.tripId }?.trip.destination ?? "a trip"
            let text = I18n.tr("notif.default.addedToTrip", ["name": adderName, "destination": destination], language: lang)
            await notificationCenter.pushJoinNotification(text: text, tripName: destination, dedupId: "real_added_\(row.tripId)_\(myUserId)")
        }

        UserDefaults.standard.set(nowISO, forKey: lastCheckKey)
    }
}
