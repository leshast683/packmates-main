import SwiftUI
import PhotosUI

/// Port of profile.html — a navy hero banner (avatar, greeting, bio,
/// Explorer Level progress bar), a 3-stat row, and one accordion
/// "Settings" card (Personal Data / Security / Subscription /
/// Notifications / Privacy / Language / Temperature Unit / Help Center)
/// matching web's settings-row/settings-panel structure exactly, instead
/// of the earlier bare system Form. Travel Style/Timeline/AI Insights
/// cards aren't ported — no data layer exists for them yet on either
/// platform phase plan.
struct ProfileView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = ProfileViewModel()
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var showDeleteConfirmation = false
    @State private var showSignOutConfirmation = false
    @State private var exportURL: URL?
    @State private var isEditingHero = false
    @State private var editName = ""
    @State private var editLocation = ""
    @State private var editBio = ""

    var body: some View {
        ScrollView {
            if viewModel.isLoading {
                ProgressView().padding(.top, 80)
            } else {
                VStack(spacing: 14) {
                    heroBanner
                    statsRow
                    settingsCard
                    signOutButton
                }
                .padding(16)
                .padding(.bottom, 40)
            }
        }
        .background(Brand.bg)
        .task { await viewModel.load() }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: Hero banner

    private var heroBanner: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Brand.navyDeep, Brand.navyMid, Brand.tealA.opacity(0.7)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            avatarImage
                            Image(systemName: "camera.fill")
                                .font(.system(size: 11)).foregroundStyle(Brand.navyDeep)
                                .frame(width: 24, height: 24)
                                .background(.white, in: Circle())
                                .overlay(Circle().stroke(Brand.navyDeep, lineWidth: 1.5))
                        }
                    }
                    .buttonStyle(.plain)
                    .onChange(of: avatarPickerItem) {
                        Task { await loadAvatar() }
                    }

                    if isEditingHero {
                        editFields
                    } else {
                        displayInfo
                    }
                }

                explorerLevelBar
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    private var avatarImage: some View {
        Group {
            if let avatar = viewModel.profile.avatar, let data = Data(base64Encoded: avatar.components(separatedBy: ",").last ?? ""), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable()
            } else {
                ZStack {
                    Circle().fill(.white.opacity(0.15))
                    Text(String((viewModel.profile.name ?? "T").prefix(1)).uppercased())
                        .font(.blauerNue(.heavy, size: 24)).foregroundStyle(.white)
                }
            }
        }
        .scaledToFill()
        .frame(width: 64, height: 64)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 2))
    }

    private var displayInfo: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(greetingText).font(.blauerNue(.heavy, size: 18)).foregroundStyle(.white)
                Button {
                    editName = viewModel.profile.name ?? ""
                    editLocation = viewModel.profile.location ?? ""
                    editBio = viewModel.profile.bio ?? ""
                    isEditingHero = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 6) {
                Image(systemName: "mappin.circle.fill").font(.system(size: 11))
                Text(viewModel.profile.location?.isEmpty == false ? viewModel.profile.location! : "Explorer")
            }
            .font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.7))
            if let bio = viewModel.profile.bio, !bio.isEmpty {
                Text(bio).font(.montserrat(size: 11.5)).foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    private var greetingText: String {
        let name = viewModel.profile.name?.isEmpty == false ? viewModel.profile.name! : "Traveler"
        return "Hey, \(name)! 👋"
    }

    private var editFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Display name", text: $editName)
                .textFieldStyle(.plain)
                .font(.montserrat(.semibold, size: 13)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            TextField("Your city", text: $editLocation)
                .textFieldStyle(.plain)
                .font(.montserrat(size: 12)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            TextField("Short bio (max 30 chars)", text: $editBio)
                .textFieldStyle(.plain)
                .font(.montserrat(size: 12)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: editBio) { editBio = String(editBio.prefix(30)) }
            HStack(spacing: 8) {
                Button {
                    viewModel.profile.name = editName
                    viewModel.profile.location = editLocation
                    viewModel.profile.bio = editBio
                    isEditingHero = false
                    Task { await viewModel.save() }
                } label: {
                    Text("Save").font(.montserrat(.bold, size: 11.5)).foregroundStyle(Brand.navyDeep)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(.white, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                Button {
                    isEditingHero = false
                } label: {
                    Text("Cancel").font(.montserrat(.semibold, size: 11.5)).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.2), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var explorerLevelBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "star.fill").font(.system(size: 14)).foregroundStyle(Color(hex: "f5c518"))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("\(viewModel.badgeTier.name) Level").font(.montserrat(.bold, size: 11.5)).foregroundStyle(.white)
                    Spacer()
                    Text(viewModel.nextTier != nil ? "\(viewModel.totalItemsPacked)/\(viewModel.nextTier!.min)" : "Max level")
                        .font(.montserrat(size: 10)).foregroundStyle(.white.opacity(0.6))
                }
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 99).fill(.white.opacity(0.18)).frame(height: 5)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 99).fill(.white)
                                .frame(width: geo.size.width * viewModel.levelProgress, height: 5)
                        }
                }
                .frame(height: 5)
            }
        }
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.14), lineWidth: 1))
    }

    private func loadAvatar() async {
        guard let item = avatarPickerItem,
              let data = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else { return }
        let maxDimension: CGFloat = 400
        let scale = min(1, maxDimension / max(uiImage.size.width, uiImage.size.height))
        let newSize = CGSize(width: uiImage.size.width * scale, height: uiImage.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in uiImage.draw(in: CGRect(origin: .zero, size: newSize)) }
        guard let jpegData = resized.jpegData(compressionQuality: 0.7) else { return }
        viewModel.profile.avatar = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
        await viewModel.save()
    }

    // MARK: Stats row

    private var statsRow: some View {
        HStack(spacing: 10) {
            statCard(icon: "calendar", tint: Brand.green, value: "\(viewModel.statTrips)", label: "Trips")
            statCard(icon: "bag.fill", tint: Color(hex: "ea580c"), value: "\(viewModel.totalItemsPacked)", label: "Items Packed")
            statCard(icon: "globe", tint: Color(hex: "7c3aed"), value: "\(viewModel.statDestinations)", label: "Destinations")
        }
    }

    private func statCard(icon: String, tint: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            Text(value).font(.blauerNue(.heavy, size: 18)).foregroundStyle(Brand.textPrimary)
            Text(label).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1))
    }

    // MARK: Settings card

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Settings").font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            Divider().background(Brand.border)

            settingsRow(icon: "person.crop.circle.fill", gradient: [Color(hex: "60a5fa"), Color(hex: "2563eb")], title: "Personal Data", subtitle: "Name, email, phone & gender") {
                personalDataPanel
            }
            settingsRow(icon: "lock.fill", gradient: [Color(hex: "fcd34d"), Color(hex: "d97706")], title: "Security", subtitle: "Password & login security") {
                securityPanel
            }
            settingsRow(icon: "creditcard.fill", gradient: [Color(hex: "a78bfa"), Color(hex: "7c3aed")], title: "Subscription", subtitle: "Manage your plan", badge: "Free Plan") {
                subscriptionPanel
            }
            settingsRow(icon: "bell.fill", gradient: [Color(hex: "fb923c"), Color(hex: "ea580c")], title: "Notifications", subtitle: "Alerts and emails") {
                notificationsPanel
            }
            settingsRow(icon: "shield.fill", gradient: [Color(hex: "34d399"), Color(hex: "059669")], title: "Privacy", subtitle: "Data controls & visibility") {
                privacyPanel
            }
            languageRow
            temperatureRow
            settingsRow(icon: "questionmark.circle.fill", gradient: [Color(hex: "fb7185"), Color(hex: "e11d48")], title: "Help Center", subtitle: "Support and FAQs", isLast: true) {
                helpPanel
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    @ViewBuilder
    private func settingsRow<Panel: View>(
        icon: String, gradient: [Color], title: String, subtitle: String, badge: String? = nil, isLast: Bool = false,
        @ViewBuilder panel: @escaping () -> Panel
    ) -> some View {
        DisclosureGroup {
            panel().padding(.horizontal, 16).padding(.bottom, 16)
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 11)
                    .fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 38, height: 38)
                    .overlay(Image(systemName: icon).font(.system(size: 15)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary)
                    Text(subtitle).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
                }
                Spacer()
                if let badge {
                    Text(badge).font(.montserrat(.bold, size: 9.5)).foregroundStyle(Brand.greenDark)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Brand.green.opacity(0.12), in: Capsule())
                }
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        if !isLast { Divider().background(Brand.border).padding(.leading, 16) }
    }

    private var personalDataPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            settingsField(label: "Full Name", text: Binding(get: { viewModel.profile.pdName ?? "" }, set: { viewModel.profile.pdName = $0 }), placeholder: "Your full name")
            settingsField(label: "Email", text: Binding(get: { viewModel.profile.pdEmail ?? "" }, set: { viewModel.profile.pdEmail = $0 }), placeholder: "you@example.com")
            settingsField(label: "Phone", text: Binding(get: { viewModel.profile.pdPhone ?? "" }, set: { viewModel.profile.pdPhone = $0 }), placeholder: "+1 (555) 000-0000")
            VStack(alignment: .leading, spacing: 6) {
                Text("Gender").font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textSecondary)
                HStack(spacing: 6) {
                    genderButton("male", label: "Male")
                    genderButton("female", label: "Female")
                    genderButton("nonbinary", label: "Non-binary")
                }
            }
            saveButton("Save Changes") { Task { await viewModel.save() } }
        }
    }

    private func genderButton(_ value: String, label: String) -> some View {
        let selected = viewModel.profile.gender == value
        return Button { viewModel.profile.gender = value } label: {
            Text(label).font(.montserrat(.semibold, size: 11))
                .foregroundStyle(selected ? .white : Brand.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? Brand.green : Brand.bg, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var securityPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            settingsSecureField(label: "Current Password", text: $viewModel.currentPassword)
            settingsSecureField(label: "New Password", text: $viewModel.newPassword)
            settingsSecureField(label: "Confirm New Password", text: $viewModel.confirmPassword)
            if let message = viewModel.passwordChangeMessage {
                Text(message).font(.montserrat(size: 11)).foregroundStyle(viewModel.passwordChangeSucceeded ? Brand.greenDark : .red)
            }
            saveButton("Update Password") { Task { await viewModel.changePassword() } }
                .disabled(viewModel.currentPassword.isEmpty || viewModel.newPassword.isEmpty)
        }
    }

    private var subscriptionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Free Tier").font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.textPrimary)
                    Text("Up to 3 packing lists · Basic features").font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                }
                Spacer()
                Text("Active").font(.montserrat(.bold, size: 9.5)).foregroundStyle(Brand.navyMid)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Brand.navyMid.opacity(0.12), in: Capsule())
            }
            .padding(10)
            .background(Brand.bg, in: RoundedRectangle(cornerRadius: 10))
            Text("Upgrade to Pro for unlimited lists, smart weather packing, and real-time collaboration.")
                .font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
            Text("Upgrade to Pro →").font(.montserrat(.bold, size: 12)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 11)
                .background(Brand.border, in: RoundedRectangle(cornerRadius: 10))
                .opacity(0.5)
        }
    }

    private var notificationsPanel: some View {
        VStack(spacing: 4) {
            toggleRow(title: "Email Alerts", subtitle: "Trip reminders and updates", isOn: Binding(get: { viewModel.profile.notif.email }, set: { viewModel.profile.notif.email = $0 }))
            toggleRow(title: "Push Notifications", subtitle: "In-app alerts", isOn: Binding(get: { viewModel.profile.notif.push }, set: { viewModel.profile.notif.push = $0 }))
            toggleRow(title: "Packing Reminders", subtitle: "24h before departure", isOn: Binding(get: { viewModel.profile.notif.reminders }, set: { viewModel.profile.notif.reminders = $0 }))
            toggleRow(title: "Weekly Newsletter", subtitle: "Tips, feature updates, and news", isOn: Binding(get: { viewModel.profile.notif.updates }, set: { viewModel.profile.notif.updates = $0 }))
        }
        .onChange(of: viewModel.profile.notif) {
            Task { await viewModel.save() }
        }
    }

    private var privacyPanel: some View {
        VStack(spacing: 4) {
            toggleRow(title: "Analytics", subtitle: "Help improve Packmates AI", isOn: Binding(get: { viewModel.profile.privacy.analytics }, set: { viewModel.profile.privacy.analytics = $0 }))
            toggleRow(title: "Personalisation", subtitle: "Tailored suggestions", isOn: Binding(get: { viewModel.profile.privacy.personalise }, set: { viewModel.profile.privacy.personalise = $0 }))
            toggleRow(title: "Share Usage Data", subtitle: "Anonymous statistics", isOn: Binding(get: { viewModel.profile.privacy.share }, set: { viewModel.profile.privacy.share = $0 }))
            toggleRow(title: "Show Me in Community Travelers", subtitle: "Visible on the Discover page", isOn: $viewModel.profile.discoverable)

            HStack(spacing: 8) {
                Button {
                    Task { exportURL = await viewModel.exportDataFileURL() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle").font(.system(size: 12))
                        Text("Export My Data").font(.montserrat(.bold, size: 11.5))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(Brand.navyMid, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .sheet(item: Binding(get: { exportURL.map(IdentifiableURL.init) }, set: { exportURL = $0?.url })) { wrapped in
                    ShareLink(item: wrapped.url).padding()
                }

                Button {
                    showDeleteConfirmation = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash").font(.system(size: 12))
                        Text("Delete Account").font(.montserrat(.bold, size: 11.5))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(Color(hex: "c0392b"), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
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
            .padding(.top, 6)
        }
        .onChange(of: viewModel.profile.privacy) {
            Task { await viewModel.save() }
        }
        .onChange(of: viewModel.profile.discoverable) {
            Task { await viewModel.save() }
        }
    }

    private var languageRow: some View {
        settingsNoPanelRow(icon: "globe", gradient: [Color(hex: "38bdf8"), Color(hex: "0284c7")], title: "Language", subtitle: "Choose your app language") {
            Picker("", selection: Binding(get: { viewModel.profile.language ?? "en" }, set: { viewModel.profile.language = $0 })) {
                ForEach(ProfileViewModel.availableLanguages, id: \.0) { code, label in
                    Text(label).tag(code)
                }
            }
            .onChange(of: viewModel.profile.language) {
                if let language = viewModel.profile.language {
                    LanguageManager.shared.currentLanguage = language
                }
                Task { await viewModel.save() }
            }
        }
    }

    private var temperatureRow: some View {
        settingsNoPanelRow(icon: "thermometer.medium", gradient: [Color(hex: "fb923c"), Color(hex: "ea580c")], title: "Temperature Unit", subtitle: "Choose °F or °C") {
            Picker("", selection: Binding(get: { viewModel.profile.tempUnit ?? "F" }, set: { viewModel.profile.tempUnit = $0 })) {
                Text("°F").tag("F")
                Text("°C").tag("C")
            }
            .onChange(of: viewModel.profile.tempUnit) {
                Task { await viewModel.save() }
            }
        }
    }

    @ViewBuilder
    private func settingsNoPanelRow<Control: View>(icon: String, gradient: [Color], title: String, subtitle: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11)
                .fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 38, height: 38)
                .overlay(Image(systemName: icon).font(.system(size: 15)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary)
                Text(subtitle).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
            }
            Spacer()
            control().pickerStyle(.menu).tint(Brand.textPrimary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        Divider().background(Brand.border).padding(.leading, 16)
    }

    private var helpPanel: some View {
        VStack(alignment: .leading, spacing: 2) {
            faqItem(q: "How do I create a packing list?", a: "Head to the Home tab and tap the + button. Give it a destination, set your travel dates and activities, then your smart packing list is generated automatically.")
            faqItem(q: "Can I share lists with others?", a: "Yes! Open any trip, tap the share icon, and send an invite link. Collaborators can view and check off items in real time.")
            faqItem(q: "I forgot my password. What do I do?", a: "On the login screen tap \"Forgot password?\" and enter your email. We'll send a reset link. Check your spam folder if it doesn't arrive.")
            faqItem(q: "How do I contact support?", a: "Send us a message and we'll get back to you, typically within 24 hours on business days.")
        }
    }

    private func faqItem(q: String, a: String) -> some View {
        DisclosureGroup {
            Text(a).font(.montserrat(size: 11.5)).foregroundStyle(Brand.textSecondary)
                .padding(.top, 2).padding(.bottom, 10)
        } label: {
            Text(q).font(.montserrat(.semibold, size: 12.5)).foregroundStyle(Brand.textPrimary)
                .padding(.vertical, 10)
        }
    }

    // MARK: Shared field helpers

    private func settingsField(label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textSecondary)
            TextField(placeholder, text: text)
                .font(.montserrat(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Brand.bg, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.border, lineWidth: 1))
        }
    }

    private func settingsSecureField(label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textSecondary)
            SecureField("••••••••", text: text)
                .font(.montserrat(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Brand.bg, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.border, lineWidth: 1))
        }
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.montserrat(.semibold, size: 12)).foregroundStyle(Brand.textPrimary)
                Text(subtitle).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
            }
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().tint(Brand.green)
        }
        .padding(.vertical, 6)
    }

    private func saveButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.montserrat(.bold, size: 12.5)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 11)
                .background(Brand.green, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    // MARK: Sign out

    private var signOutButton: some View {
        Button {
            showSignOutConfirmation = true
        } label: {
            Text("Sign Out").font(.montserrat(.bold, size: 13)).foregroundStyle(Color(hex: "c0392b"))
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: "c0392b").opacity(0.25), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .confirmationDialog("Sign out?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task { await appState.signOut() }
            }
            Button("Cancel", role: .cancel) {}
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
