import Foundation
import Supabase

/// Port of auth.js's `DB.saveProfile`/`DB.syncProfile`.
///
/// Architectural simplification vs. the web app (deliberate, not an
/// oversight): the web version's key-by-key merge-on-read exists
/// specifically to protect an unsynced LOCAL edit (localStorage) from
/// being clobbered by a background Supabase pull — a hazard created by its
/// local-first-with-eventual-sync model. This native app has no competing
/// local cache for profile data (same direct-Supabase pattern already used
/// by TripRepository/PackingStateRepository), so a plain fetch/save with no
/// merge step carries the same real-world guarantee with less code.
actor ProfileRepository {
    private let syncGuard = SyncGuard<UUID>()

    private struct ProfileRow: Decodable {
        let id: UUID
        var name: String?
        var handle: String?
        var avatar: String?
        var gender: String?
        var pdName: String?
        var pdEmail: String?
        var pdPhone: String?
        var notif: NotificationSettings
        var privacy: PrivacySettings
        var discoverable: Bool
        var bio: String?
        var location: String?
        var language: String?
        var tempUnit: String?
        var tourSeen: Bool
        var favoriteActivities: [String]
        var createdAt: String?

        enum CodingKeys: String, CodingKey {
            case id, name, handle, avatar, gender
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

    /// Separate Encodable type (not just reusing ProfileRow's synthesized
    /// encoding) because Swift's auto-synthesis calls `encodeIfPresent` for
    /// Optional properties, which OMITS a nil field from the JSON entirely
    /// rather than encoding `null` — and PostgREST's upsert treats a
    /// missing key as "leave this column alone," not "clear it." Without
    /// this, clearing e.g. bio/location to empty would silently never
    /// reach the database. Every optional field is encoded explicitly so
    /// nil really means "set this column to NULL."
    private struct ProfileUpsertRow: Encodable {
        let id: UUID
        var name: String?
        var handle: String?
        var avatar: String?
        var gender: String?
        var pdName: String?
        var pdEmail: String?
        var pdPhone: String?
        var notif: NotificationSettings
        var privacy: PrivacySettings
        var discoverable: Bool
        var bio: String?
        var location: String?
        var language: String?
        var tempUnit: String?
        var tourSeen: Bool
        var favoriteActivities: [String]

        enum CodingKeys: String, CodingKey {
            case id, name, handle, avatar, gender
            case pdName = "pd_name"
            case pdEmail = "pd_email"
            case pdPhone = "pd_phone"
            case notif, privacy, discoverable, bio, location, language
            case tempUnit = "temp_unit"
            case tourSeen = "tour_seen"
            case favoriteActivities = "favorite_activities"
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id)
            try c.encode(name, forKey: .name)
            try c.encode(handle, forKey: .handle)
            try c.encode(avatar, forKey: .avatar)
            try c.encode(gender, forKey: .gender)
            try c.encode(pdName, forKey: .pdName)
            try c.encode(pdEmail, forKey: .pdEmail)
            try c.encode(pdPhone, forKey: .pdPhone)
            try c.encode(notif, forKey: .notif)
            try c.encode(privacy, forKey: .privacy)
            try c.encode(discoverable, forKey: .discoverable)
            try c.encode(bio, forKey: .bio)
            try c.encode(location, forKey: .location)
            try c.encode(language, forKey: .language)
            try c.encode(tempUnit, forKey: .tempUnit)
            try c.encode(tourSeen, forKey: .tourSeen)
            try c.encode(favoriteActivities, forKey: .favoriteActivities)
        }
    }

    func fetch(userId: UUID) async throws -> Profile {
        let rows: [ProfileRow] = try await supabase
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        guard let row = rows.first else { return Profile() }
        return Profile(
            name: row.name, handle: row.handle, avatar: row.avatar, gender: row.gender,
            pdName: row.pdName, pdEmail: row.pdEmail, pdPhone: row.pdPhone,
            notif: row.notif, privacy: row.privacy, discoverable: row.discoverable,
            bio: row.bio, location: row.location, language: row.language,
            tempUnit: row.tempUnit, tourSeen: row.tourSeen, favoriteActivities: row.favoriteActivities,
            createdAt: row.createdAt
        )
    }

    func save(userId: UUID, profile: Profile) async throws {
        await syncGuard.markDirty(userId)
        let row = ProfileUpsertRow(
            id: userId, name: profile.name, handle: profile.handle, avatar: profile.avatar,
            gender: profile.gender, pdName: profile.pdName, pdEmail: profile.pdEmail, pdPhone: profile.pdPhone,
            notif: profile.notif, privacy: profile.privacy, discoverable: profile.discoverable,
            bio: profile.bio, location: profile.location, language: profile.language,
            tempUnit: profile.tempUnit, tourSeen: profile.tourSeen, favoriteActivities: profile.favoriteActivities
        )
        try await supabase.from("profiles").upsert(row, onConflict: "id").execute()
        await syncGuard.clear(userId)
    }
}
