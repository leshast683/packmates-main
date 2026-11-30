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

    func photoURL(for query: String) async -> String? {
        let cacheKey = "pm_dest_\(query)"
        if let cached = cachedURL(key: cacheKey) { return cached }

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
            let chosen = photos[Int.random(in: 0..<min(5, photos.count))]
            let photoURL = chosen.src.medium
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
