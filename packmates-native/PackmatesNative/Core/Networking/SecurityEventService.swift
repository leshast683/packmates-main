import Foundation

/// Reports a failed sign-in to `/api/security-event`, which records it to
/// the `security_events` table.
///
/// The website has done this since the endpoint was written; the app never
/// did. That left the one table built to spot a password-guessing run
/// blind to attempts made through the app — the easier target of the two,
/// since nothing about a native client is rate-limited by a browser.
///
/// Deliberately unauthenticated, and deliberately fire-and-forget. A
/// failed login has no session by definition, so there is no JWT to send;
/// the endpoint defends itself instead with an allowlist of event types,
/// field-length caps and a per-IP hourly cap. And a reporting call that
/// could block, throw or surface its own failure would be worse than the
/// thing it reports — every path here swallows and returns.
actor SecurityEventService {
    static let shared = SecurityEventService()

    private struct Body: Encodable {
        let eventType: String
        let email: String
        enum CodingKeys: String, CodingKey {
            case eventType = "event_type"
            case email
        }
    }

    /// Mirrors auth.js's `_reportSecurityEvent('login_failed', norm)` —
    /// same event type, same normalised email, same endpoint.
    nonisolated func reportLoginFailed(email: String) {
        Task { await self.send(eventType: "login_failed", email: email) }
    }

    private func send(eventType: String, email: String) async {
        guard var request = Self.request() else { return }
        // The server caps this too; trimming here keeps us inside its 2KB
        // body limit without relying on it.
        request.httpBody = try? JSONEncoder().encode(
            Body(eventType: eventType, email: String(email.prefix(320)))
        )
        _ = try? await URLSession.shared.data(for: request)
    }

    private static func request() -> URLRequest? {
        guard let url = URL(string: "https://packmatesai.com/api/security-event") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        /* The endpoint reads Origin for its CORS allowlist. URLSession
           sends none, and the endpoint only *sets* the header rather than
           rejecting on it, so this is about the row's provenance rather
           than passing a check — same reasoning as ErrorLogService. */
        request.setValue("https://packmatesai.com", forHTTPHeaderField: "Origin")
        return request
    }
}
