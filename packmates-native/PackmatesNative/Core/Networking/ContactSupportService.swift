import Foundation

/// Port of profile.html's submitContactSupport() — calls the existing
/// `/api/contact-support` endpoint (JWT-authed, rate-limited server-side
/// at 5/hour/user), unchanged on the backend.
actor ContactSupportService {
    private struct Body: Encodable {
        let name: String
        let email: String
        let message: String
    }

    private struct ErrorResponse: Decodable {
        let error: String?
    }

    /// Returns nil on success, or a user-facing error message on failure -
    /// matching the server's own `{error}` response shape so the message
    /// shown is whatever the backend actually said went wrong (rate
    /// limit, validation, etc.), not a generic client-side guess.
    func send(name: String, email: String, message: String) async -> String? {
        guard let session = try? await supabase.auth.session else {
            return "Please log in again."
        }
        var request = URLRequest(url: URL(string: "https://packmatesai.com/api/contact-support")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONEncoder().encode(Body(name: name, email: email, message: message))

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return "Failed to send your message. Please try again."
            }
            if (200..<300).contains(http.statusCode) { return nil }
            let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data)
            return decoded?.error ?? "Failed to send your message. Please try again."
        } catch {
            return "Failed to send your message. Please try again."
        }
    }
}
