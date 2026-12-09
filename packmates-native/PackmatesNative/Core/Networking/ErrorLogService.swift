import Foundation
import UIKit

/// Native half of the web's client error reporting — posts to the same
/// `/api/log-error` endpoint, into the same `error_logs` table.
///
/// Five web pages have reported failures here for a while; the app
/// reported nothing, so a native-only breakage was invisible unless a
/// user wrote in about it. This closes that.
///
/// Deliberately fire-and-forget. A reporting call that throws, blocks, or
/// surfaces its own failure would be worse than the bug it is reporting,
/// so every path here swallows and returns.
actor ErrorLogService {
    static let shared = ErrorLogService()

    private struct Body: Encodable {
        let message: String
        let stack: String
        let page: String
        let context: [String: String]
    }

    /// `page` is the web field name; here it carries the screen or
    /// subsystem ("PackingList", "TripRepository.save") so the two
    /// clients' rows stay queryable together.
    nonisolated func report(_ error: Error, page: String, context: [String: String] = [:]) {
        report(message: String(describing: error), page: page, context: context)
    }

    nonisolated func report(message: String, page: String, context: [String: String] = [:]) {
        Task { await self.send(message: message, page: page, context: context) }
    }

    private func send(message: String, page: String, context: [String: String]) async {
        /* Endpoint requires a JWT (RLS attributes the row to auth.uid()).
           Logged out there is nothing to attribute, so drop it rather than
           retry — an anonymous error here is not worth a 401 round trip. */
        guard let session = try? await supabase.auth.session else { return }

        var ctx = context
        ctx["platform"] = "ios"
        ctx["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        ctx["build"] = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        ctx["os"] = await UIDevice.current.systemVersion

        var request = URLRequest(url: URL(string: "https://packmatesai.com/api/log-error")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        /* The server reads Origin for its CORS allow-list; URLSession sends
           none, and the endpoint only *sets* the header rather than
           rejecting on it, so this is here to keep the row's provenance
           obvious rather than to pass a check. */
        request.setValue("https://packmatesai.com", forHTTPHeaderField: "Origin")

        // Server caps these anyway; trimming here keeps us under its 8KB body limit.
        let body = Body(
            message: String(message.prefix(2000)),
            stack: Thread.callStackSymbols.prefix(12).joined(separator: "\n").prefix(2000).description,
            page: String(page.prefix(200)),
            context: ctx
        )
        request.httpBody = try? JSONEncoder().encode(body)

        _ = try? await URLSession.shared.data(for: request)
    }
}
