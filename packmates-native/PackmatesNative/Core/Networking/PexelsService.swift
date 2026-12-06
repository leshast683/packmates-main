import Foundation

/// Port of discover.html's fetchDestPhoto()/getDestCache()/setDestCache() —
/// calls the existing `/api/pexels` proxy (keeps the Pexels key
/// server-side, JWT-authed, rate-limited) and caches the chosen photo URL
/// for 7 days per query string, matching CACHE_TTL exactly.
actor PexelsService {
    private static let cacheTTL: TimeInterval = 7 * 24 * 60 * 60

    private struct CacheEntry: Codable {
        let url: String
        let timestamp: Date
    }

    private struct PexelsResponse: Decodable {
        struct Photo: Decodable {
            struct Src: Decodable { let medium: String }
            let src: Src
        }
        let photos: [Photo]?
    }

    /// `excluding` is a photo URL this call must not return — used where two
    /// photos of the same destination appear on one screen (the trip banner
    /// and the forecast card) and landing on the same shot twice looks like a
    /// mistake. A different query alone doesn't guarantee it, since Pexels
    /// happily returns the same popular photo for both.
    func photoURL(for query: String, excluding excluded: String? = nil) async -> String? {
        let cacheKey = "pm_dest_\(query)"
        if let cached = cachedURL(key: cacheKey), cached != excluded { return cached }

        guard let session = try? await supabase.auth.session else { return nil }
        var components = URLComponents(string: "https://packmatesai.com/api/pexels")!
        components.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "orientation", value: "landscape"),
            URLQueryItem(name: "per_page", value: "5"),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let decoded = try JSONDecoder().decode(PexelsResponse.self, from: data)
            guard let photos = decoded.photos, !photos.isEmpty else { return nil }
            let candidates = photos.map(\.src.medium).filter { $0 != excluded }
            // Falling back to the full set keeps a one-result query working
            // rather than returning nothing at all.
            guard let photoURL = candidates.randomElement() ?? photos.first?.src.medium else { return nil }
            setCachedURL(photoURL, key: cacheKey)
            return photoURL
        } catch {
            return nil
        }
    }

    private func cachedURL(key: String) -> String? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let entry = try? JSONDecoder().decode(CacheEntry.self, from: data),
              Date().timeIntervalSince(entry.timestamp) < Self.cacheTTL else {
            return nil
        }
        return entry.url
    }

    private func setCachedURL(_ url: String, key: String) {
        guard let data = try? JSONEncoder().encode(CacheEntry(url: url, timestamp: Date())) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
