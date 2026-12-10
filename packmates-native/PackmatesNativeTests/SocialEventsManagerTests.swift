import Testing
@testable import PackmatesNative
import Supabase
import Auth
import Foundation

/// supabase-swift's default session storage is Keychain-backed with a
/// fixed, project-derived service identifier — TWO default-configured
/// SupabaseClient instances pointing at the SAME project silently clobber
/// each other's session in that shared Keychain item. An in-memory store
/// keeps a second client's session genuinely independent within one
/// process (the ready-made `InMemoryLocalStorage` in supabase-swift's own
/// TestHelpers module is `package`-scoped and not visible here, so this is
/// a minimal from-scratch equivalent).
final class InMemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    private let lock = NSLock()

    func store(key: String, value: Data) throws {
        lock.lock(); defer { lock.unlock() }
        storage[key] = value
    }

    func retrieve(key: String) throws -> Data? {
        lock.lock(); defer { lock.unlock() }
        return storage[key]
    }

    func remove(key: String) throws {
        lock.lock(); defer { lock.unlock() }
        storage[key] = nil
    }
}

/// Live test against the real Supabase project, using a SECOND, independent
/// SupabaseClient instance to represent a second account — the app's global
/// `supabase` client holds only one session at a time, so true two-account
/// concurrency needs its own client, not the shared repositories (which all
/// go through the global client intentionally).
///
/// Scope note: the live-subscription path (`start()`) reuses the same
/// RealtimeV2 API already proven correct by Phase 2's RealtimeCollabManager
/// tests, so it isn't separately re-verified with two live concurrent
/// sessions here — this focuses on the catch-up-on-load path instead,
/// which is both more reliable to test (no realtime-timing flakiness) and
/// the one genuinely new piece of logic in this file.
@Suite("SocialEventsManager (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct SocialEventsManagerTests {
    @Test("catch-up finds a real 'added to trip' event — self-joining by invite code does NOT count (added_by == own id), only an owner's add_packmate_to_trip call does")
    func catchUpFindsRealOwnerInitiatedAdd() async throws {
        let secondClient = SupabaseClient(
            supabaseURL: Config.supabaseURL,
            supabaseKey: Config.supabaseAnonKey,
            options: SupabaseClientOptions(
                auth: SupabaseClientOptions.AuthOptions(storage: InMemoryAuthStorage())
            )
        )

        // Account A (owner, via the app's global client).
        let auth = AuthService()
        let loginA = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(loginA == .success)
        let userIdA = try await supabase.auth.session.user.id

        // Account B (throwaway, via the second independent client).
        let emailB = "native-dev-social-\(Int(Date().timeIntervalSince1970))@packmatesai.com"
        let signUpResponse = try await secondClient.auth.signUp(email: emailB, password: "ThrowawaySocial#123!")
        guard case .session(let sessionB) = signUpResponse else {
            Issue.record("Expected an immediate session on sign-up (confirm-email is off on this project)")
            return
        }
        let userIdB = sessionB.user.id

        let tripRepo = TripRepository()

        // Trip 1: B joins by invite code — establishes the "shared a trip"
        // precondition add_packmate_to_trip requires. This is a SELF-join
        // (added_by == B's own id), so it must NOT produce any "added"
        // notification for B — confirmed by this test asserting only ONE
        // matching notification shows up later, from trip 2.
        let trip1Id = "native-test-social1-\(Int(Date().timeIntervalSince1970))"
        let inviteCode1 = "TESTCODE1-\(Int(Date().timeIntervalSince1970))"
        let trip1 = Trip(
            id: trip1Id, name: nil, destination: "Shareville", destinationLang: "en", destinationCountry: "United States",
            fromDate: "2026-09-01", toDate: "2026-09-05", travelers: 1, activityCategories: [], activities: [],
            notes: nil, airline: nil, inviteCode: inviteCode1, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()), ownerEmail: nil, imageUrl: nil
        )
        try await tripRepo.saveTrip(trip1, ownerId: userIdA)
        struct JoinParams: Encodable { let pInviteCode: String
            enum CodingKeys: String, CodingKey { case pInviteCode = "p_invite_code" }
        }
        _ = try await secondClient.rpc("join_trip_by_code", params: JoinParams(pInviteCode: inviteCode1)).execute()

        // Trip 2: A (owner) explicitly adds B via add_packmate_to_trip —
        // THIS sets added_by = A's id (different from B's own id), which
        // is the real "I was added by someone" event.
        let trip2Id = "native-test-social2-\(Int(Date().timeIntervalSince1970))"
        let trip2 = Trip(
            id: trip2Id, name: nil, destination: "Addedburg", destinationLang: "en", destinationCountry: "United States",
            fromDate: "2026-10-01", toDate: "2026-10-05", travelers: 1, activityCategories: [], activities: [],
            notes: nil, airline: nil, inviteCode: nil, weatherTags: [],
            createdAt: ISO8601DateFormatter().string(from: Date()), ownerEmail: nil, imageUrl: nil
        )
        try await tripRepo.saveTrip(trip2, ownerId: userIdA)
        struct AddPackmateParams: Encodable { let pTripId: String; let pUserId: UUID
            enum CodingKeys: String, CodingKey { case pTripId = "p_trip_id", pUserId = "p_user_id" }
        }
        try await supabase.rpc("add_packmate_to_trip", params: AddPackmateParams(pTripId: trip2Id, pUserId: userIdB)).execute()

        // Now run B's catch-up (as B, via the second client) and confirm
        // it finds exactly the trip 2 "added" event, and nothing for trip 1.
        try await Task.sleep(for: .seconds(2))
        UserDefaults.standard.removeObject(forKey: "pm_notif_lastcheck_\(userIdB.uuidString)")
        let notificationCenterB = NotificationCenterService(userId: userIdB, weatherService: WeatherService())
        let social = SocialEventsManager()
        await social.catchUpMissedEvents(myUserId: userIdB, notificationCenter: notificationCenterB)

        let notifs = await notificationCenterB.allNotifications()
        let trip2Notif = notifs.first { $0.dedupId == "real_added_\(trip2Id)_\(userIdB.uuidString)" }
        let trip1Notif = notifs.first { $0.dedupId.contains(trip1Id) }

        #expect(trip2Notif != nil)
        #expect(trip2Notif?.text.contains("Addedburg") == true)
        #expect(trip1Notif == nil) // self-join must never generate an "added" notification

        // Cleanup: delete both trips (as owner A) and the throwaway B account.
        try await tripRepo.deleteOrLeaveTrip(trip1Id, currentUserId: userIdA)
        try await tripRepo.deleteOrLeaveTrip(trip2Id, currentUserId: userIdA)
        var deleteRequest = URLRequest(url: URL(string: "https://packmatesai.com/api/delete-account")!)
        deleteRequest.httpMethod = "DELETE"
        deleteRequest.setValue("Bearer \(sessionB.accessToken)", forHTTPHeaderField: "Authorization")
        _ = try? await URLSession.shared.data(for: deleteRequest)
    }
}
