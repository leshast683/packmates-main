import Foundation

/// Port of auth.js's `DB.registerDeviceToken()` — upserts on token alone
/// (device_tokens.token is uniquely constrained), so re-registering the
/// same device is a no-op, and a token previously registered to someone
/// else (a device reset/resold and signed into by a new person) gets
/// reassigned to the current user instead of erroring out.
actor DeviceTokenRepository {
    private struct DeviceTokenRow: Encodable {
        let userId: UUID
        let token: String
        let platform: String
        let updatedAt: String
        enum CodingKeys: String, CodingKey {
            case userId = "user_id", token, platform
            case updatedAt = "updated_at"
        }
    }

    func register(token: String, userId: UUID, platform: String = "ios") async throws {
        let row = DeviceTokenRow(userId: userId, token: token, platform: platform, updatedAt: ISO8601DateFormatter().string(from: Date()))
        try await supabase.from("device_tokens").upsert(row, onConflict: "token").execute()
    }
}
