import Foundation
import Supabase

@MainActor
@Observable
final class ProfileViewModel {
    var profile = Profile()
    var isLoading = true
    var errorMessage: String?
    var badgeTier: BadgeTier = BadgeLevels.tiers[0]
    var totalItemsPacked = 0
    var isSaving = false
    var isDeletingAccount = false
    var statTrips = 0
    var statDestinations = 0

    var currentPassword = ""
    var newPassword = ""
    var confirmPassword = ""
    var passwordChangeMessage: String?
    var passwordChangeSucceeded = false

    private let profileRepository = ProfileRepository()
    private let badgeLevelsService = BadgeLevelsService()
    private let authService = AuthService()
    private(set) var userId: UUID?
    private(set) var userEmail: String?

    static let availableLanguages = [
        ("en", "English"), ("es", "Español"), ("uk", "Українська"), ("pt", "Português"),
        ("de", "Deutsch"), ("fr", "Français"), ("ja", "日本語"),
    ]

    func load() async {
        isLoading = true
        defer { isLoading = false }
        guard let session = try? await supabase.auth.session else { return }
        userId = session.user.id
        userEmail = session.user.email
        do {
            profile = try await profileRepository.fetch(userId: session.user.id)
        } catch {
            errorMessage = "Couldn't load your profile. Please try again."
        }
        totalItemsPacked = await badgeLevelsService.totalItemsPacked(userId: session.user.id)
        badgeTier = BadgeLevels.tier(for: totalItemsPacked)

        let trips = (try? await TripRepository().fetchTrips()) ?? []
        statTrips = trips.count
        statDestinations = Set(trips.map(\.trip.destination).filter { !$0.isEmpty }).count
    }

    /// Next tier above the current one, or nil at the top tier — used by
    /// the Explorer Level progress bar.
    var nextTier: BadgeTier? {
        BadgeLevels.tiers.first { $0.min > badgeTier.min }
    }

    var levelProgress: Double {
        guard let nextTier else { return 1 }
        let span = Double(nextTier.min - badgeTier.min)
        guard span > 0 else { return 1 }
        return min(1, max(0, Double(totalItemsPacked - badgeTier.min) / span))
    }

    func save() async {
        guard let userId else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await profileRepository.save(userId: userId, profile: profile)
        } catch {
            errorMessage = "Couldn't save your changes. Please try again."
        }
    }

    func changePassword() async {
        guard let userEmail else { return }
        passwordChangeSucceeded = false
        guard !newPassword.isEmpty else {
            passwordChangeMessage = nil
            return
        }
        guard newPassword == confirmPassword else {
            passwordChangeMessage = "New passwords don't match."
            return
        }
        let outcome = await authService.changePassword(currentPassword: currentPassword, newPassword: newPassword, email: userEmail)
        switch outcome {
        case .success:
            passwordChangeSucceeded = true
            passwordChangeMessage = "Password updated."
            currentPassword = ""
            newPassword = ""
            confirmPassword = ""
        case .failure(let message):
            passwordChangeMessage = message
        case .needsEmailConfirmation:
            break
        }
    }

    /// Returns true on success — caller (the view) is responsible for
    /// signing out and navigating away, matching how AppState already
    /// owns all root-navigation decisions.
    func deleteAccount() async -> Bool {
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        let outcome = await authService.deleteAccount()
        if case .failure(let message) = outcome {
            errorMessage = message
        }
        return outcome == .success
    }

    /// Pure client-side bundle of the user's data for Export — no server
    /// call, matching Auth.exportData()'s equivalent.
    func exportDataFileURL() async -> URL? {
        guard let userId else { return nil }
        struct ExportBundle: Encodable {
            let profile: Profile
            let trips: [Trip]
        }
        let tripRepo = TripRepository()
        let trips = ((try? await tripRepo.fetchTrips()) ?? []).map(\.trip)
        let bundle = ExportBundle(profile: profile, trips: trips)
        guard let data = try? JSONEncoder().encode(bundle) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("packmates-export-\(userId.uuidString).json")
        try? data.write(to: url)
        return url
    }
}
