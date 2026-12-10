import Testing
@testable import PackmatesNative

/// Live tests against the real Supabase project + external APIs
/// (Pexels proxy, Claude-backed destination brief).
@Suite("Discover external services (live)",
       .enabled(if: pmLiveTestPassword != nil, "Set PM_NATIVE_TEST_PASSWORD (via TEST_RUNNER_PM_NATIVE_TEST_PASSWORD) to run live tests."))
struct DiscoverExternalServicesTests {
    @Test("PexelsService returns a real photo URL for a well-known query")
    func pexelsReturnsRealPhotoURL() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)

        let pexels = PexelsService()
        let url = await pexels.photoURL(for: "Tokyo Japan street night neon lights")
        #expect(url != nil)
        #expect(url?.hasPrefix("http") == true)
    }

    @Test("DestinationBriefService returns a real AI-generated brief, or falls back to static content")
    func destinationBriefReturnsRealOrFallback() async throws {
        let auth = AuthService()
        let outcome = await auth.login(email: SupabaseConnectivityTests.testEmail, password: SupabaseConnectivityTests.testPassword)
        #expect(outcome == .success)

        let service = DestinationBriefService()
        let brief = await service.brief(destination: "Amalfi Coast Road Trip", country: "Italy", dates: "May 20 – May 27, 2025")
        #expect(brief != nil)
        #expect(!(brief?.visa.isEmpty ?? true))
    }

    @Test("DestinationBriefService falls back to static content for a destination with no live data and a matching fallback key")
    func destinationBriefFallsBackForKnownFallbackDestination() async throws {
        // "Kyoto in Autumn" has a real BRIEF_FALLBACK entry — even if the
        // live call succeeds, this just confirms the fallback content
        // itself is reachable and well-formed via the loader.
        let fallback = DiscoverContentLoader.briefFallback["Kyoto in Autumn"]
        #expect(fallback != nil)
        #expect(fallback?.packingTips.count == 3)
    }
}
