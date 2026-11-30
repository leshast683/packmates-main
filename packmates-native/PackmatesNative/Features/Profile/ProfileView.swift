import SwiftUI
import PhotosUI

struct ProfileView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = ProfileViewModel()
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var showDeleteConfirmation = false
    @State private var showSignOutConfirmation = false
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    form
                }
            }
            .navigationTitle("Profile")
            .task { await viewModel.load() }
        }
    }

    private var form: some View {
        Form {
            accountHeroSection
            badgeSection
            securitySection
            subscriptionSection
            notificationsSection
            privacySection
            languageSection
            dataSection
            faqSection
            signOutSection
        }
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 90) }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - Account hero

    private var accountHeroSection: some View {
        Section("Account") {
            PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                HStack {
                    avatarImage
                    Text("Change Photo")
                }
            }
            .onChange(of: avatarPickerItem) {
                Task { await loadAvatar() }
            }

            TextField("Name", text: Binding(get: { viewModel.profile.name ?? "" }, set: { viewModel.profile.name = $0 }))
            TextField("Location", text: Binding(get: { viewModel.profile.location ?? "" }, set: { viewModel.profile.location = $0 }))
            TextField("Bio", text: Binding(get: { viewModel.profile.bio ?? "" }, set: { viewModel.profile.bio = String($0.prefix(200)) }), axis: .vertical)

            Button {
                Task { await viewModel.save() }
            } label: {
                if viewModel.isSaving { ProgressView() } else { Text("Save Changes") }
            }
            .disabled(viewModel.isSaving)
        }
    }

    private var avatarImage: some View {
        Group {
            if let avatar = viewModel.profile.avatar, let data = Data(base64Encoded: avatar.components(separatedBy: ",").last ?? ""), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable()
            } else {
                Image(systemName: "person.circle.fill").resizable().foregroundStyle(.secondary)
            }
        }
        .scaledToFill()
        .frame(width: 48, height: 48)
        .clipShape(Circle())
    }

    private func loadAvatar() async {
        guard let item = avatarPickerItem,
              let data = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else { return }
        // Downscale before storing as a base64 data URL — the web app
        // stores the picked image completely unresized; no reason to
        // carry that over here.
        let maxDimension: CGFloat = 400
        let scale = min(1, maxDimension / max(uiImage.size.width, uiImage.size.height))
        let newSize = CGSize(width: uiImage.size.width * scale, height: uiImage.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in uiImage.draw(in: CGRect(origin: .zero, size: newSize)) }
        guard let jpegData = resized.jpegData(compressionQuality: 0.7) else { return }
        viewModel.profile.avatar = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
    }

    // MARK: - Badge

    private var badgeSection: some View {
        Section("Badge Level") {
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.badgeTier.name).font(.montserrat(.bold, size: 17))
                Text("\(viewModel.totalItemsPacked) items packed")
                    .font(.montserrat(size: 12))
                    .foregroundStyle(.secondary)
                if let nextTier = BadgeLevels.tiers.first(where: { $0.min > viewModel.badgeTier.min }) {
                    ProgressView(value: Double(viewModel.totalItemsPacked - viewModel.badgeTier.min), total: Double(nextTier.min - viewModel.badgeTier.min))
                    Text("\(nextTier.min - viewModel.totalItemsPacked) items to \(nextTier.name)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Security

    private var securitySection: some View {
        Section("Security") {
            SecureField("Current Password", text: $viewModel.currentPassword)
            SecureField("New Password", text: $viewModel.newPassword)
            SecureField("Confirm New Password", text: $viewModel.confirmPassword)
            if let message = viewModel.passwordChangeMessage {
                Text(message).foregroundStyle(viewModel.passwordChangeSucceeded ? .green : .red)
            }
            Button("Change Password") {
                Task { await viewModel.changePassword() }
            }
            .disabled(viewModel.currentPassword.isEmpty || viewModel.newPassword.isEmpty)
        }
    }

    // MARK: - Subscription (static, no real logic exists in the web app either)

    private var subscriptionSection: some View {
        Section("Subscription") {
            HStack {
                Text("Free Plan")
                Spacer()
                Button("Upgrade") {}.disabled(true)
            }
        }
    }

    // MARK: - Notifications

    private var notificationsSection: some View {
        Section("Notifications") {
            Toggle("Email Alerts", isOn: Binding(get: { viewModel.profile.notif.email }, set: { viewModel.profile.notif.email = $0 }))
            Toggle("Push Notifications", isOn: Binding(get: { viewModel.profile.notif.push }, set: { viewModel.profile.notif.push = $0 }))
            Toggle("Packing Reminders", isOn: Binding(get: { viewModel.profile.notif.reminders }, set: { viewModel.profile.notif.reminders = $0 }))
            Toggle("Weekly Newsletter", isOn: Binding(get: { viewModel.profile.notif.updates }, set: { viewModel.profile.notif.updates = $0 }))
        }
        .onChange(of: viewModel.profile.notif) {
            Task { await viewModel.save() }
        }
    }

    // MARK: - Privacy

    private var privacySection: some View {
        Section("Privacy") {
            Toggle("Analytics", isOn: Binding(get: { viewModel.profile.privacy.analytics }, set: { viewModel.profile.privacy.analytics = $0 }))
            Toggle("Personalization", isOn: Binding(get: { viewModel.profile.privacy.personalise }, set: { viewModel.profile.privacy.personalise = $0 }))
            Toggle("Share Usage Data", isOn: Binding(get: { viewModel.profile.privacy.share }, set: { viewModel.profile.privacy.share = $0 }))
            Toggle("Show Me in Community Travelers", isOn: $viewModel.profile.discoverable)
        }
        .onChange(of: viewModel.profile.privacy) {
            Task { await viewModel.save() }
        }
        .onChange(of: viewModel.profile.discoverable) {
            Task { await viewModel.save() }
        }
    }

    // MARK: - Language / temp unit

    private var languageSection: some View {
        Section("Language & Units") {
            Picker("Language", selection: Binding(get: { viewModel.profile.language ?? "en" }, set: { viewModel.profile.language = $0 })) {
                ForEach(ProfileViewModel.availableLanguages, id: \.0) { code, label in
                    Text(label).tag(code)
                }
            }
            Picker("Temperature", selection: Binding(get: { viewModel.profile.tempUnit ?? "F" }, set: { viewModel.profile.tempUnit = $0 })) {
                Text("Fahrenheit").tag("F")
                Text("Celsius").tag("C")
            }
        }
        .onChange(of: viewModel.profile.language) {
            // Updated immediately (not waiting on the save round-trip) so
            // the UI re-renders in the new language right away — unlike
            // the web app, which needs a full page reload for its
            // persistent nav bar, SwiftUI just re-renders on its own.
            if let language = viewModel.profile.language {
                LanguageManager.shared.currentLanguage = language
            }
            Task { await viewModel.save() }
        }
        .onChange(of: viewModel.profile.tempUnit) {
            Task { await viewModel.save() }
        }
    }

    // MARK: - Data / delete account

    private var dataSection: some View {
        Section("Your Data") {
            Button("Export My Data") {
                Task { exportURL = await viewModel.exportDataFileURL() }
            }
            .sheet(item: Binding(get: { exportURL.map(IdentifiableURL.init) }, set: { exportURL = $0?.url })) { wrapped in
                ShareLink(item: wrapped.url)
                    .padding()
            }

            Button("Delete Account", role: .destructive) {
                showDeleteConfirmation = true
            }
            .confirmationDialog("Delete your account? This can't be undone.", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete Account", role: .destructive) {
                    Task {
                        if await viewModel.deleteAccount() {
                            await appState.signOut()
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - FAQ

    private var faqSection: some View {
        Section("FAQ") {
            DisclosureGroup("How does packing suggestion work?") {
                Text("Packmates builds your list from your destination, dates, and activities — including live weather.")
                    .font(.caption)
            }
            DisclosureGroup("Can I share a trip with others?") {
                Text("Yes — invite packmates with your trip's invite code, and everyone's packing updates sync live.")
                    .font(.caption)
            }
        }
    }

    // MARK: - Sign out

    private var signOutSection: some View {
        Section {
            Button("Sign Out", role: .destructive) {
                showSignOutConfirmation = true
            }
            .confirmationDialog("Sign out?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) {
                    Task { await appState.signOut() }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

#Preview {
    ProfileView()
}
