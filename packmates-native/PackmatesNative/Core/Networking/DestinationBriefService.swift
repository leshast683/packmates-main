import Foundation

/// Port of discover.html's fetchBrief()/getBriefCache()/setBriefCache() —
/// calls the existing `/api/destination-brief` endpoint (Claude-generated
/// visa/currency/weather/safety/packingTips), cached 24h per destination,
/// falling back to the static 3-destination BRIEF_FALLBACK content when
/// nothing cached exists yet and the live call fails.
///
/// Note: discover.html's own fetch call to this endpoint omits the
/// Authorization header even though the server explicitly checks for one
/// (api/destination-brief.js:41) — likely a latent bug there. This client
/// sends it properly, since that's what the server actually requires to
/// pass auth/rate-limiting.
actor DestinationBriefService {
    private static let cacheTTL: TimeInterval = 24 * 60 * 60

    private struct CacheEntry: Codable {
        let brief: DestinationBrief
        let timestamp: Date
    }

    func brief(destination: String, country: String, dates: String?) async -> DestinationBrief? {
        let cacheKey = "pm_brief_\(destination)"
        if let cached = cachedBrief(key: cacheKey) { return cached }

        if let live = await fetchLive(destination: destination, country: country, dates: dates) {
            setCachedBrief(live, key: cacheKey)
            return live
        }

        return DiscoverContentLoader.briefFallback[destination]
    }

    private func fetchLive(destination: String, country: String, dates: String?) async -> DestinationBrief? {
        guard let session = try? await supabase.auth.session else { return nil }
        var request = URLRequest(url: URL(string: "https://packmatesai.com/api/destination-brief")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        var body: [String: String] = ["destination": destination, "country": country]
        if let dates { body["dates"] = dates }
        request.httpBody = try? JSONEncoder().encode(body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return try JSONDecoder().decode(DestinationBrief.self, from: data)
        } catch {
            return nil
        }
    }

    private func cachedBrief(key: String) -> DestinationBrief? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let entry = try? JSONDecoder().decode(CacheEntry.self, from: data),
              Date().timeIntervalSince(entry.timestamp) < Self.cacheTTL else {
            return nil
        }
        return entry.brief
    }

    private func setCachedBrief(_ brief: DestinationBrief, key: String) {
        guard let data = try? JSONEncoder().encode(CacheEntry(brief: brief, timestamp: Date())) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
