import Foundation

/// Mirrors the `profiles` table columns actually used by Settings.
/// `pd_name`/`pd_email`/`pd_phone` are a separate "Personal Data" panel,
/// distinct from the account hero's `name`.
struct NotificationSettings: Codable, Sendable, Equatable {
    var email = true
    var push = true
    var reminders = true
    var updates = false

    init() {}

    // Custom decoding: a missing key falls back to its default above,
    // matching the web app's `profile.notif || {}` + per-field `?? default`
    // pattern — Swift's synthesized Decodable would otherwise require every
    // key present, which real rows in this project don't always have.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        email = try c.decodeIfPresent(Bool.self, forKey: .email) ?? true
        push = try c.decodeIfPresent(Bool.self, forKey: .push) ?? true
        reminders = try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? true
        updates = try c.decodeIfPresent(Bool.self, forKey: .updates) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case email, push, reminders, updates
    }
}

struct PrivacySettings: Codable, Sendable, Equatable {
    var analytics = true
    var personalise = true
    var share = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        analytics = try c.decodeIfPresent(Bool.self, forKey: .analytics) ?? true
        personalise = try c.decodeIfPresent(Bool.self, forKey: .personalise) ?? true
        share = try c.decodeIfPresent(Bool.self, forKey: .share) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case analytics, personalise, share
    }
}

struct Profile: Codable, Sendable, Equatable {
    var name: String?
    var handle: String?
    var avatar: String?
    var gender: String?
    var pdName: String?
    var pdEmail: String?
    var pdPhone: String?
    var notif = NotificationSettings()
    var privacy = PrivacySettings()
    var discoverable = false
    var bio: String?
    var location: String?
    var language: String?
    var tempUnit: String?
    var tourSeen = false
    var favoriteActivities: [String] = []
    /// Server-managed, read-only - never written back via ProfileUpsertRow.
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case name, handle, avatar, gender
        case pdName = "pd_name"
        case pdEmail = "pd_email"
        case pdPhone = "pd_phone"
        case notif, privacy, discoverable, bio, location, language
        case tempUnit = "temp_unit"
        case tourSeen = "tour_seen"
        case favoriteActivities = "favorite_activities"
        case createdAt = "created_at"
    }
}
