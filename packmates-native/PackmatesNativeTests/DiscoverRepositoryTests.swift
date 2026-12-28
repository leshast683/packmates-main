import Testing
@testable import PackmatesNative
import Supabase
import Foundation

@Suite("DiscoverRepository (pure logic)")
struct DiscoverRepositoryPureLogicTests {
    @Test("activity-to-style mapping matches ACTIVITY_TO_STYLE exactly")
    func activityToStyleMapping() {
        #expect(DiscoverRepository.stylesFromActivities(["Beach", "Swimming", "Hiking"]) == ["Beach", "Hiking"])
        #expect(DiscoverRepository.stylesFromActivities(["Baby", "Theme Park", "Road Trip"]).isEmpty)
        #expect(DiscoverRepository.stylesFromActivities(["Cruise"]) == ["Luxury"])
    }

    @Test("trip-count level tiers match _realLevelForTrips boundaries")
    func levelForTripsBoundaries() {
        #expect(DiscoverRepository.levelForTrips(0) == "Beginner ⭐")
        #expect(DiscoverRepository.levelForTrips(1) == "Beginner ⭐")
        #expect(DiscoverRepository.levelForTrips(2) == "Adventurer ⭐")
        #expect(DiscoverRepository.levelForTrips(3) == "Adventurer ⭐")
        #expect(DiscoverRepository.levelForTrips(4) == "Wanderer ⭐⭐")
        #expect(DiscoverRepository.levelForTrips(6) == "Wanderer ⭐⭐")
        #expect(DiscoverRepository.levelForTrips(7) == "Explorer ⭐⭐⭐")
        #expect(DiscoverRepository.levelForTrips(12) == "Explorer ⭐⭐⭐")
        #expect(DiscoverRepository.levelForTrips(13) == "Globetrotter ⭐⭐⭐⭐")
        #expect(DiscoverRepository.levelForTrips(25) == "Globetrotter ⭐⭐⭐⭐")
        #expect(DiscoverRepository.levelForTrips(26) == "World Citizen ⭐⭐⭐⭐⭐")
        #expect(DiscoverRepository.levelForTrips(100) == "World Citizen ⭐⭐⭐⭐⭐")
    }

    @Test("name capitalization normalizes regardless of input casing")
    func nameCapitalization() {
        #expect(DiscoverRepository.capitalizedName("JOHN SMITH") == "John Smith")
        #expect(DiscoverRepository.capitalizedName("jane doe") == "Jane Doe")
        #expect(DiscoverRepository.capitalizedName("mAtT") == "Matt")
    }

    @Test("hash-derived color/destination are stable for the same user id")
    func hashDerivedAssignmentsAreStable() {
        let userId = UUID()
        let color1 = DiscoverRepository.colorForUser(userId)
        let color2 = DiscoverRepository.colorForUser(userId)
        let dest1 = DiscoverRepository.coverDestForUser(userId)
        let dest2 = DiscoverRepository.coverDestForUser(userId)
        #expect(color1 == color2)
        #expect(dest1 == dest2)
        #expect(DiscoverContentLoader.realMemberColors.contains(color1))
        #expect(DiscoverContentLoader.realMemberDests.contains(dest1))
    }
}

/// Live tests against the real Supabase project.
@Suite("DiscoverRepository (live)", .serialized,
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct DiscoverRepositoryLiveTests {
    @Test("fetchRealTravelers returns only discoverable users, with real server-computed stats — NOT the caller themselves (get_discoverable_travelers excludes auth.uid())")
    func fetchRealTravelersReturnsRealData() async throws {
        // Account A (caller, via the app's global client) is who calls
        // fetchRealTravelers() — the RPC explicitly excludes auth.uid()
        // from its own results (confirmed in the migration SQL), so a
        // second, independent account/client is required to verify a
        // discoverable profile actually shows up for someone ELSE.
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)

        let secondClient = SupabaseClient(
            supabaseURL: Config.supabaseURL,
            supabaseKey: Config.supabaseAnonKey,
            options: SupabaseClientOptions(auth: SupabaseClientOptions.AuthOptions(storage: InMemoryAuthStorage()))
        )
        let emailB = "native-dev-discover-\(Int(Date().timeIntervalSince1970))@packmatesai.com"
        let signUpResponse = try await secondClient.auth.signUp(email: emailB, password: "ThrowawayDiscover#123!")
        guard case .session(let sessionB) = signUpResponse else {
            Issue.record("Expected an immediate session on sign-up (confirm-email is off on this project)")
            return
        }
        let userIdB = sessionB.user.id

        struct ProfileUpdate: Encodable {
            let discoverable: Bool
            /* Required since 20261203000001: the RPC screens out profiles
               with a blank name server-side, so a signed-up-but-unnamed
               account like this one is no longer discoverable at all. */
            let name: String
            let bio: String
            let favoriteActivities: [String]
            enum CodingKeys: String, CodingKey { case discoverable, name, bio, favoriteActivities = "favorite_activities" }
        }
        try await secondClient.from("profiles")
            .update(ProfileUpdate(discoverable: true, name: "Discover Test",
                                  bio: "Live discover test bio", favoriteActivities: ["Beach", "Hiking"]))
            .eq("id", value: userIdB)
            .execute()

        let discoverRepo = DiscoverRepository()
        /* Everyone, not the default twelve. The same migration changed the
           ordering to md5(id || today) — a stable daily shuffle — so B is
           in the default slice only by luck, and asserting on it there
           would pass or fail depending on the date and how many people are
           discoverable. */
        let all = await discoverRepo.fetchRealTravelers(limit: 1000)
        let foundB = all.first { $0.userId == userIdB }

        #expect(foundB != nil)
        #expect(foundB?.isReal == true)
        #expect(foundB?.travelStyles.contains("Beach") == true)
        #expect(foundB?.travelStyles.contains("Hiking") == true)

        // What the default slice must hold whoever is in it: never the
        // caller, and never a nameless profile.
        let slice = await discoverRepo.fetchRealTravelers()
        let callerId = try await supabase.auth.session.user.id
        #expect(!slice.contains { $0.userId == callerId })
        #expect(!slice.contains { $0.name.trimmingCharacters(in: .whitespaces).isEmpty })

        // Cleanup: delete the throwaway B account.
        var deleteRequest = URLRequest(url: URL(string: "https://packmatesai.com/api/delete-account")!)
        deleteRequest.httpMethod = "DELETE"
        deleteRequest.setValue("Bearer \(sessionB.accessToken)", forHTTPHeaderField: "Authorization")
        _ = try? await URLSession.shared.data(for: deleteRequest)
    }

    @Test("follow/unfollow persists against the real followed_travelers table")
    func followUnfollowPersists() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)
        let userId = try await supabase.auth.session.user.id

        let discoverRepo = DiscoverRepository()
        let demoKey = "SM" // Sofia Martinez's demo avatar code

        let before = await discoverRepo.isFollowing(userId: userId, followKey: demoKey)
        await discoverRepo.setFollowing(userId: userId, followKey: demoKey, following: !before)
        let after = await discoverRepo.isFollowing(userId: userId, followKey: demoKey)
        #expect(after == !before)

        // Restore original state.
        await discoverRepo.setFollowing(userId: userId, followKey: demoKey, following: before)
        let restored = await discoverRepo.isFollowing(userId: userId, followKey: demoKey)
        #expect(restored == before)
    }
}
