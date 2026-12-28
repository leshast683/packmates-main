import SwiftUI
import PhotosUI
import UIKit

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
    @Environment(TabRouter.self) private var tabRouter
    @State private var viewModel = ProfileViewModel()
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var showAvatarSourceChoice = false
    @State private var showLibraryPicker = false
    @State private var showCamera = false
    @State private var showCameraDenied = false
    @State private var showDeleteConfirmation = false
    @State private var showSignOutConfirmation = false
    @State private var exportURL: URL?
    @State private var isEditingHero = false
    @State private var editName = ""
    @State private var editLocation = ""
    @State private var editBio = ""
    @State private var showContactSupport = false
    @State private var showPackmatesList = false
    @State private var showProComingSoon = false
    @State private var heroVideoURL = Self.heroVideoURL
    @State private var language = LanguageManager.shared
    @State private var profileRefresh = RefreshCoalescer()

    var body: some View {
        ScrollView {
            if viewModel.isLoading {
                ProgressView().padding(.top, 80)
            } else {
                VStack(spacing: 0) {
                    // Full-bleed, no horizontal padding, bleeds up behind
                    // the status bar - everything else below keeps the
                    // normal 16pt card margins.
                    heroBanner

                    VStack(spacing: 14) {
                        statsRow
                        travelStyleCard
                        recentPackingListsCard
                        settingsCard
                        travelTimelineCard
                        aiInsightsCard
                        footerCard
                    }
                    .padding(16)
                    .padding(.bottom, 96)
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Brand.bg)
        .task { await viewModel.load() }
        /* Explorer level, items-packed and the Recent Packing Lists totals
           all derive from packing state; the packmates count from who you
           follow. Both were read once at launch. */
        .onReceive(NotificationCenter.default.publisher(for: .packingStateDidChange)) { _ in
            profileRefresh.schedule { await viewModel.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .packmatesDidChange)) { _ in
            profileRefresh.schedule { await viewModel.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .suggestedTotalDidChange)) { _ in
            profileRefresh.schedule { await viewModel.load() }
        }
        /* Every tab stays mounted for the whole session, so this alert
           presents over whatever is actually on screen — a background
           refresh of the profile failing put "Couldn't load your profile"
           on top of the packing list. It only interrupts while Profile is
           the tab being looked at. */
        .alert("Error", isPresented: .init(
            get: { viewModel.errorMessage != nil && tabRouter.selected == .profile },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .overlay {
            if showContactSupport {
                ContactSupportSheet(
                    onDismiss: { showContactSupport = false },
                    prefillName: viewModel.profile.name, prefillEmail: viewModel.userEmail
                )
                .transition(.opacity)
            }
        }
        .overlay {
            if showPackmatesList {
                PackmatesListSheet(viewModel: viewModel, onDismiss: { showPackmatesList = false })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showContactSupport)
        .animation(.easeOut(duration: 0.2), value: showPackmatesList)
    }

    // MARK: Hero banner

    private var heroBanner: some View {
        ZStack(alignment: .bottomLeading) {
            LoopingVideoPlayer(url: heroVideoURL)
                .overlay(
                    LinearGradient(colors: [.black.opacity(0.4), .black.opacity(0.2), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                )

            if isEditingHero {
                // Avatar stays put on the leading edge while editing (only
                // the streak badge hides) - the fields sit beside it, not
                // in place of it.
                HStack(alignment: .top, spacing: 14) {
                    avatarPickerButton
                    editFields
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            } else {
                VStack(alignment: .leading, spacing: 28) {
                    HStack(alignment: .top, spacing: 14) {
                        avatarPickerButton
                        displayInfo
                        Spacer()
                    }

                    explorerLevelBar
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)

                VStack {
                    HStack {
                        Spacer()
                        streakBadge
                    }
                    Spacer()
                }
                .padding(.top, 86)
                .padding(.horizontal, 18)
            }
        }
        .frame(height: 300)
        .clipped()
    }

    private var streakBadge: some View {
        VStack(spacing: 2) {
            Text(language.tr("profile.streak.title").uppercased()).font(.montserrat(.bold, size: 7.5)).tracking(0.6).foregroundStyle(.white.opacity(0.6))
            Text("\(viewModel.packingStreakValue)").font(.blauerNue(.heavy, size: 20)).foregroundStyle(.white)
            Text(language.tr("profile.streak.days")).font(.montserrat(size: 8)).foregroundStyle(.white.opacity(0.5))
            Text(viewModel.packingStreakLabel).font(.montserrat(.bold, size: 8)).foregroundStyle(Brand.green2)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.12), lineWidth: 1))
    }

    /// Tapping the avatar asks where the photo should come from. It used
    /// to go straight to the photo library despite wearing a camera glyph,
    /// which is the one thing the icon promised it would do.
    private var avatarPickerButton: some View {
        Button { showAvatarSourceChoice = true } label: {
            ZStack(alignment: .bottomTrailing) {
                avatarImage
                Image(systemName: "camera")
                    .font(.system(size: 12)).foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(.black.opacity(0.45), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 1.5))
            }
        }
        .buttonStyle(.plain)
        .confirmationDialog("", isPresented: $showAvatarSourceChoice, titleVisibility: .hidden) {
            // Hidden where there is no camera to use — the Simulator, and
            // any device whose camera is unavailable.
            if CameraAccess.isAvailable {
                Button(language.tr("profile.avatar.takePhoto")) {
                    Task { await startCameraCapture() }
                }
            }
            Button(language.tr("profile.avatar.chooseLibrary")) { showLibraryPicker = true }
            Button(language.tr("profile.deleteModal.cancel"), role: .cancel) {}
        }
        .photosPicker(isPresented: $showLibraryPicker, selection: $avatarPickerItem, matching: .images)
        .onChange(of: avatarPickerItem) {
            Task { await loadAvatar() }
        }
        .fullScreenCover(isPresented: $showCamera) {
            AvatarCameraPicker { image in
                Task { await applyAvatar(image) }
            }
            .ignoresSafeArea()
        }
        .alert(language.tr("profile.avatar.cameraDeniedTitle"), isPresented: $showCameraDenied) {
            Button(language.tr("profile.avatar.openSettings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button(language.tr("profile.deleteModal.cancel"), role: .cancel) {}
        } message: {
            Text(language.tr("profile.avatar.cameraDeniedBody"))
        }
    }

    /// Asks for camera access before presenting anything. Letting the
    /// picker raise the prompt itself means a refusal leaves the person
    /// looking at a black capture view with no explanation.
    private func startCameraCapture() async {
        switch await CameraAccess.request() {
        case .granted:     showCamera = true
        case .denied:      showCameraDenied = true
        case .unavailable: break
        }
    }

    private var avatarImage: some View {
        Group {
            if let avatar = viewModel.profile.avatar, let data = Data(base64Encoded: avatar.components(separatedBy: ",").last ?? ""), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable()
            } else {
                ZStack {
                    Circle().fill(Color(hex: "b4dccd").opacity(0.88))
                    Text(String((viewModel.profile.name?.isEmpty == false ? viewModel.profile.name! : "T").prefix(1)).uppercased())
                        .font(.blauerNue(.heavy, size: 28)).foregroundStyle(Brand.navy)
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
                // Gender is deliberately NOT shown here. It's collected to pick
                // gendered packing items, not as something to display back on
                // the profile card; it still lives under Personal Data, where
                // it can be read and changed.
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
            VStack(alignment: .leading, spacing: 4) {
                locationMetaRow(text: viewModel.profile.location?.isEmpty == false ? viewModel.profile.location! : language.tr("profile.hero.locationDefault"))
                metaRow(icon: "calendar", text: joinedText)
                Button {
                    showPackmatesList = true
                    Task { await viewModel.loadPackmates() }
                } label: {
                    metaRow(icon: "person.2", text: language.tr(viewModel.statPackmates == 1 ? "profile.hero.packmatesCountSingular" : "profile.hero.packmatesCountPlural", ["count": "\(viewModel.statPackmates)"]))
                }
                .buttonStyle(.plain)
            }
            if let bio = viewModel.profile.bio, !bio.isEmpty {
                Text(bio).font(.montserrat(size: 11.5)).foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    private func metaRow(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11))
            Text(text)
        }
        .font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.7))
    }

    /// Port of profile.html's .hero-meta-item location SVG
    /// (`M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0118 0z` + a hollow ring at
    /// its center) - no SF Symbol matches this exact teardrop-with-ring
    /// shape (mappin.circle looks like a blob, mappin has a solid dot).
    private func locationMetaRow(text: String) -> some View {
        HStack(spacing: 6) {
            LocationPinIcon().stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 11, height: 11)
            Text(text)
        }
        .font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.7))
    }

    private var joinedText: String {
        guard let raw = viewModel.profile.createdAt else { return language.tr("profile.hero.joinedDefault") }
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = isoFormatter.date(from: raw) ?? {
            isoFormatter.formatOptions = [.withInternetDateTime]
            return isoFormatter.date(from: raw)
        }()
        guard let date else { return language.tr("profile.hero.joinedDefault") }
        let display = DateFormatter()
        display.dateFormat = "MMM yyyy"
        return language.tr("profile.hero.joinedWithDate", ["date": display.string(from: date)])
    }

    private var greetingText: String {
        guard let name = viewModel.profile.name, !name.isEmpty else { return language.tr("profile.hero.greeting") }
        return language.tr("profile.hero.greetingWithName", ["name": name])
    }

    /// These fields sit on a dark panel over the cover photo, and SwiftUI
    /// renders an unstyled placeholder in its default secondary grey —
    /// which on that background is effectively invisible, so the fields
    /// read as blank rather than as "tell us where you're based". A
    /// styled `prompt` is the only way to colour it; `.foregroundStyle`
    /// on the TextField colours the typed text, not the placeholder.
    private static func prompt(_ text: String) -> Text {
        Text(text).foregroundColor(.white.opacity(0.62))
    }

    private var editFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("", text: $editName, prompt: Self.prompt(language.tr("profile.hero.namePlaceholder")))
                .textFieldStyle(.plain)
                .font(.montserrat(.semibold, size: 14)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 13)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 11))

            TextField("", text: $editLocation, prompt: Self.prompt(language.tr("profile.hero.locationPlaceholder")))
                .textFieldStyle(.plain)
                .font(.montserrat(size: 13)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 13)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 11))

            ZStack(alignment: .trailing) {
                TextField("", text: $editBio, prompt: Self.prompt(language.tr("profile.hero.bioPlaceholder")))
                    .textFieldStyle(.plain)
                    .font(.montserrat(size: 13)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 13)
                    .padding(.trailing, 28)
                    .onChange(of: editBio) { editBio = String(editBio.prefix(30)) }
                Text("\(30 - editBio.count)")
                    .font(.montserrat(size: 10)).foregroundStyle(.white.opacity(0.4))
                    .padding(.trailing, 12)
            }
            .frame(maxWidth: .infinity)
            .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 11))

            HStack(spacing: 8) {
                Button {
                    viewModel.profile.name = editName
                    viewModel.profile.location = editLocation
                    viewModel.profile.bio = editBio
                    isEditingHero = false
                    Task { await viewModel.save() }
                } label: {
                    Text(language.tr("profile.hero.save")).font(.montserrat(.bold, size: 12.5)).foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button {
                    isEditingHero = false
                } label: {
                    Text(language.tr("profile.hero.cancel")).font(.montserrat(.semibold, size: 12.5)).foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
    }

    private var explorerLevelBar: some View {
        HStack(spacing: 10) {
            Group {
                if let uiImage = Self.bundledImage(Self.badgeAsset(for: viewModel.badgeTier.name)) {
                    Image(uiImage: uiImage).resizable().scaledToFit()
                } else {
                    Image(systemName: "star.fill").font(.system(size: 30)).foregroundStyle(Color(hex: "f5c518"))
                }
            }
            .frame(width: 46, height: 46)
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
        await applyAvatar(uiImage)
    }

    /// One path for both sources: downscale, JPEG, store as a data URL.
    private func applyAvatar(_ uiImage: UIImage) async {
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
        HStack(spacing: 8) {
            statCard(icon: "calendar", value: "\(viewModel.statTrips)", label: language.tr("profile.stats.trips"), sub: language.tr("profile.stats.allTime"))
            statCard(icon: "suitcase.fill", value: "\(viewModel.currentTripPacked)", label: language.tr("profile.stats.itemsPacked"), sub: language.tr("profile.stats.currentTrip"))
            statCard(icon: "globe", value: "\(viewModel.statDestinations)", label: language.tr("profile.stats.destinations"), sub: language.tr("profile.stats.explored"))
            statCard(icon: "person.2.fill", value: "\(viewModel.statPackmates)", label: language.tr("profile.stats.packmates"), sub: language.tr("profile.stats.viewAll"))
        }
    }

    /// Port of profile.html's .stat-card - every icon box is the SAME navy
    /// gradient with a white glyph (the web CSS's per-stat "--green/
    /// --orange/--purple/--teal" class names turn out to share one
    /// background rule and never actually recolor anything).
    private func statCard(icon: String, value: String, label: String, sub: String) -> some View {
        VStack(alignment: .center, spacing: 5) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(
                    LinearGradient(colors: [Color(hex: "1a4d6e"), Brand.navy], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 7)
                )
            Text(value).font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
            Text(label).font(.montserrat(size: 8.5)).foregroundStyle(Brand.textTertiary).lineLimit(1).minimumScaleFactor(0.8)
            Text(sub).font(.montserrat(.semibold, size: 7.5)).foregroundStyle(Brand.green).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8).padding(.vertical, 10)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
    }

    // MARK: Shared card chrome

    private func cardHeader(_ title: String, trailing: String? = nil) -> some View {
        HStack {
            Text(title).font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
            Spacer()
            if let trailing {
                Text(trailing).font(.montserrat(.bold, size: 11)).foregroundStyle(Brand.tealA)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
    }

    // MARK: Travel Style

    private var travelStyleCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(language.tr("profile.travelStyle.title")).font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
                Text(language.tr("profile.travelStyle.subtitle")).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            Divider().background(Brand.border).padding(.horizontal, 16)

            if viewModel.travelStyleTags.isEmpty {
                Text(language.tr("profile.travelStyle.empty"))
                    .font(.montserrat(size: 11.5)).foregroundStyle(Brand.textTertiary)
                    .padding(16)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(viewModel.travelStyleTags) { tag in
                        HStack(spacing: 6) {
                            if let uiImage = Self.bundledImage(tag.iconAsset) {
                                Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 16, height: 16)
                            }
                            Text(tag.label).font(.montserrat(.bold, size: 11.5))
                        }
                        .foregroundStyle(tag.tint)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(tag.tint.opacity(0.12), in: Capsule())
                        .overlay(Capsule().stroke(tag.tint.opacity(0.3), lineWidth: 1))
                    }
                }
                .padding(16)
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    // MARK: Recent Packing Lists

    private var recentPackingListsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            cardHeader(language.tr("profile.recentLists.title"), trailing: viewModel.recentTrips.isEmpty ? nil : language.tr("profile.aiInsights.viewAll"))
            Divider().background(Brand.border).padding(.horizontal, 16)

            if viewModel.recentTrips.isEmpty {
                Text(language.tr("profile.recentLists.createOne"))
                    .font(.montserrat(size: 11.5)).foregroundStyle(Brand.textTertiary)
                    .padding(16)
            } else {
                ForEach(Array(viewModel.recentTrips.enumerated()), id: \.element.id) { index, item in
                    recentTripRow(item)
                    if index < viewModel.recentTrips.count - 1 {
                        Divider().background(Brand.border).padding(.leading, 76)
                    }
                }
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    private func recentTripRow(_ item: ProfileRecentTrip) -> some View {
        HStack(spacing: 12) {
            Group {
                if let urlString = item.trip.imageUrl, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { Brand.border }
                    }
                } else {
                    Brand.border
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.trip.name?.isEmpty == false ? item.trip.name! : item.trip.destination)
                    .font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary).lineLimit(1)
                Text(dateRangeText(item.trip)).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 99).fill(Brand.border).frame(height: 3)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 99).fill(Brand.green)
                                .frame(width: geo.size.width * packedFraction(item), height: 3)
                        }
                }
                .frame(height: 3)
            }

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(item.packed)").font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
                Text(language.tr("profile.recentLists.ofTotal", ["total": "\(item.total)"])).font(.montserrat(size: 9)).foregroundStyle(Brand.textTertiary)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func packedFraction(_ item: ProfileRecentTrip) -> Double {
        guard item.total > 0 else { return 0 }
        return min(1, Double(item.packed) / Double(item.total))
    }

    private func dateRangeText(_ trip: Trip) -> String {
        guard let from = trip.fromDate, let to = trip.toDate else { return language.tr("profile.recentLists.datesTbd") }
        return "\(HeroCardView.display(from)) – \(HeroCardView.display(to))"
    }

    // MARK: Travel Timeline

    private var travelTimelineCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            cardHeader(language.tr("profile.timeline.title"), trailing: viewModel.timelineGroups.isEmpty ? nil : language.tr("profile.timeline.viewTrip"))
            Divider().background(Brand.border).padding(.horizontal, 16)

            if viewModel.timelineGroups.isEmpty {
                Text(language.tr("profile.timeline.empty"))
                    .font(.montserrat(size: 11.5)).foregroundStyle(Brand.textTertiary)
                    .padding(16)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(viewModel.timelineGroups, id: \.year) { group in
                        Text(group.year).font(.montserrat(.bold, size: 11)).foregroundStyle(Brand.textTertiary)
                        ForEach(group.entries) { entry in
                            timelineRow(entry)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    private func timelineRow(_ entry: TimelineEntry) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color(hex: entry.colorHex).opacity(0.14))
                Circle().stroke(Color(hex: entry.colorHex).opacity(0.35), lineWidth: 1.5)
                if let iconAsset = entry.iconAsset, let uiImage = Self.bundledImage(iconAsset) {
                    Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 16, height: 16)
                } else {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 12)).foregroundStyle(Color(hex: entry.colorHex))
                }
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text(dateRangeText(entry.trip)).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                Text(entry.trip.name?.isEmpty == false ? entry.trip.name! : entry.trip.destination)
                    .font(.montserrat(.bold, size: 12.5)).foregroundStyle(Brand.textPrimary)
            }
            Spacer()
        }
    }

    // MARK: AI Packing Insights

    private var aiInsightsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(language.tr("profile.aiInsights.title")).font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
                Text(language.tr("profile.aiInsights.subtitle")).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            Divider().background(Brand.border).padding(.horizontal, 16)

            if viewModel.aiInsights.isEmpty {
                Text(language.tr("profile.aiInsights.empty"))
                    .font(.montserrat(size: 11.5)).foregroundStyle(Brand.textTertiary)
                    .padding(16)
            } else {
                ForEach(Array(viewModel.aiInsights.enumerated()), id: \.element.id) { index, insight in
                    insightRow(insight)
                    if index < viewModel.aiInsights.count - 1 {
                        Divider().background(Brand.border).padding(.leading, 60)
                    }
                }
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    private func insightRow(_ insight: AIInsight) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11).fill(Brand.green.opacity(0.1))
                if let iconAsset = insight.iconAsset, let uiImage = UIImage(named: iconAsset) {
                    Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 22, height: 22)
                } else {
                    Image(systemName: "sparkles").font(.system(size: 15)).foregroundStyle(Brand.green)
                }
            }
            .frame(width: 40, height: 40)

            Text((try? AttributedString(markdown: insight.text)) ?? AttributedString(insight.text))
                .font(.montserrat(size: 12.5))
                .foregroundStyle(Brand.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    // MARK: Footer card

    private var footerCard: some View {
        VStack(spacing: 18) {
            Link(destination: URL(string: "https://www.instagram.com/packmatesai/")!) {
                InstagramGlyph()
                    .frame(width: 22, height: 22)
                    .frame(width: 46, height: 46)
                    .background(Brand.green.opacity(0.18), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Brand.green.opacity(0.32), lineWidth: 1))
            }
            .buttonStyle(.plain)

            VStack(spacing: 2) {
                Text(language.tr("profile.ctaBanner.title")).font(.blauerNue(.bold, size: 15)).foregroundStyle(.white)
                Text(language.tr("profile.ctaBanner.subtitle")).font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.5))
            }

            Button {
                showSignOutConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    Text(language.tr("profile.logoutModal.confirm")).font(.montserrat(.bold, size: 12.5))
                    Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 12))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.18), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .confirmationDialog(language.tr("profile.logoutModal.title"), isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
                Button(language.tr("profile.logoutModal.confirm"), role: .destructive) {
                    Task { await appState.signOut() }
                }
                Button(language.tr("profile.logoutModal.stay"), role: .cancel) {}
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Color(hex: "0b1929"), Brand.navy, Color(hex: "1a4f70")], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18)
        )
    }

    /// Same bundled hero-video pool as HomeViewModel's own (that one is
    /// private, so this is a direct per-file duplicate, matching this
    /// project's established convention).
    private static let heroVideoURL = URL(string: "https://packmatesai.com/img/hero-forest-compressed.mp4")!

    /// Port of profile.html's LEVEL_ICONS map.
    private static func badgeAsset(for tierName: String) -> String {
        switch tierName {
        case "Beginner": "badge_beginner"
        case "Adventurer": "badge_adventurer"
        case "Wanderer": "badge_wanderer"
        case "Explorer": "badge_explorer"
        case "Globetrotter": "badge_globetrotter"
        case "World Citizen": "badge_world_citizen"
        default: "badge_beginner"
        }
    }

    private static var bundledImageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = bundledImageCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        bundledImageCache[name] = image
        return image
    }

    // MARK: Settings card

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(language.tr("profile.settings.title")).font(.blauerNue(.heavy, size: 15)).foregroundStyle(Brand.textPrimary)
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            Divider().background(Brand.border)

            settingsRow(icon: "person.crop.circle.fill", gradient: [Color(hex: "60a5fa"), Color(hex: "2563eb")], title: language.tr("profile.settings.personal.title"), subtitle: language.tr("profile.settings.personal.subtitle")) {
                personalDataPanel
            }
            settingsRow(icon: "lock.fill", gradient: [Color(hex: "fcd34d"), Color(hex: "d97706")], title: language.tr("profile.settings.security.title"), subtitle: language.tr("profile.settings.security.subtitle")) {
                securityPanel
            }
            settingsRow(icon: "creditcard.fill", gradient: [Color(hex: "a78bfa"), Color(hex: "7c3aed")], title: language.tr("profile.settings.subscription.title"), subtitle: language.tr("profile.settings.subscription.subtitle"), badge: language.tr("profile.settings.subscription.freeBadge")) {
                subscriptionPanel
            }
            settingsRow(icon: "bell.fill", gradient: [Color(hex: "fb923c"), Color(hex: "ea580c")], title: language.tr("profile.settings.notifications.title"), subtitle: language.tr("profile.settings.notifications.subtitle")) {
                notificationsPanel
            }
            settingsRow(icon: "shield.fill", gradient: [Color(hex: "34d399"), Color(hex: "059669")], title: language.tr("profile.settings.privacy.title"), subtitle: language.tr("profile.settings.privacy.subtitle")) {
                privacyPanel
            }
            languageRow
            temperatureRow
            settingsRow(icon: "questionmark.circle.fill", gradient: [Color(hex: "fb7185"), Color(hex: "e11d48")], title: language.tr("profile.settings.help.title"), subtitle: language.tr("profile.settings.help.subtitle"), isLast: true) {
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
            settingsField(label: language.tr("profile.settings.personal.fullName"), text: Binding(get: { viewModel.profile.pdName ?? "" }, set: { viewModel.profile.pdName = $0 }), placeholder: language.tr("profile.settings.personal.fullNamePlaceholder"))
            settingsField(label: language.tr("profile.settings.personal.email"), text: Binding(get: { viewModel.profile.pdEmail ?? "" }, set: { viewModel.profile.pdEmail = $0 }), placeholder: language.tr("profile.settings.personal.emailPlaceholder"))
            settingsField(label: language.tr("profile.settings.personal.phone"), text: Binding(get: { viewModel.profile.pdPhone ?? "" }, set: { viewModel.profile.pdPhone = $0 }), placeholder: language.tr("profile.settings.personal.phonePlaceholder"))
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("profile.settings.personal.gender")).font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textSecondary)
                HStack(spacing: 6) {
                    genderButton("male", label: language.tr("profile.settings.personal.genderMale"))
                    genderButton("female", label: language.tr("profile.settings.personal.genderFemale"))
                    genderButton("nonbinary", label: language.tr("profile.settings.personal.genderNonbinary"))
                }
            }
            saveButton(language.tr("profile.settings.personal.saveBtn")) { Task { await viewModel.save() } }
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
            settingsSecureField(label: language.tr("profile.settings.security.current"), text: $viewModel.currentPassword)
            settingsSecureField(label: language.tr("profile.settings.security.new"), text: $viewModel.newPassword)
            settingsSecureField(label: language.tr("profile.settings.security.confirm"), text: $viewModel.confirmPassword)
            if let message = viewModel.passwordChangeMessage {
                Text(message).font(.montserrat(size: 11)).foregroundStyle(viewModel.passwordChangeSucceeded ? Brand.greenDark : .red)
            }
            saveButton(language.tr("profile.settings.security.saveBtn")) { Task { await viewModel.changePassword() } }
                .disabled(viewModel.currentPassword.isEmpty || viewModel.newPassword.isEmpty)
        }
    }

    private var subscriptionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr("profile.settings.subscription.freeTierTitle")).font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.textPrimary)
                    Text(language.tr("profile.settings.subscription.freeTierDesc")).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                }
                Spacer()
                Text(language.tr("profile.settings.subscription.activeBadge")).font(.montserrat(.bold, size: 9.5)).foregroundStyle(Brand.tealA)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Brand.tealA.opacity(0.12), in: Capsule())
            }
            .padding(10)
            .background(Brand.bg, in: RoundedRectangle(cornerRadius: 10))
            Text(language.tr("profile.settings.subscription.upgradeDesc"))
                .font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
            Button {
                showProComingSoon = true
            } label: {
                Text(language.tr("profile.settings.subscription.upgradeBtn")).font(.montserrat(.bold, size: 12)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(Brand.navyMid, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .alert(language.tr("profile.pro.comingSoonTitle"), isPresented: $showProComingSoon) {
                Button("OK") {}
            } message: {
                Text(language.tr("profile.pro.comingSoonBody"))
            }
        }
    }

    private var notificationsPanel: some View {
        VStack(spacing: 4) {
            toggleRow(title: language.tr("profile.settings.notifications.email"), subtitle: language.tr("profile.settings.notifications.emailSub"), isOn: Binding(get: { viewModel.profile.notif.email }, set: { viewModel.profile.notif.email = $0 }))
            toggleRow(title: language.tr("profile.settings.notifications.push"), subtitle: language.tr("profile.settings.notifications.pushSub"), isOn: Binding(get: { viewModel.profile.notif.push }, set: { viewModel.profile.notif.push = $0 }))
            toggleRow(title: language.tr("profile.settings.notifications.reminders"), subtitle: language.tr("profile.settings.notifications.remindersSub"), isOn: Binding(get: { viewModel.profile.notif.reminders }, set: { viewModel.profile.notif.reminders = $0 }))
            toggleRow(title: language.tr("profile.settings.notifications.newsletter"), subtitle: language.tr("profile.settings.notifications.newsletterSub"), isOn: Binding(get: { viewModel.profile.notif.updates }, set: { viewModel.profile.notif.updates = $0 }))
        }
        .onChange(of: viewModel.profile.notif) {
            Task { await viewModel.save() }
        }
    }

    private var privacyPanel: some View {
        VStack(spacing: 4) {
            toggleRow(title: language.tr("profile.settings.privacy.analytics"), subtitle: language.tr("profile.settings.privacy.analyticsSub"), isOn: Binding(get: { viewModel.profile.privacy.analytics }, set: { viewModel.profile.privacy.analytics = $0 }))
            toggleRow(title: language.tr("profile.settings.privacy.personalise"), subtitle: language.tr("profile.settings.privacy.personaliseSub"), isOn: Binding(get: { viewModel.profile.privacy.personalise }, set: { viewModel.profile.privacy.personalise = $0 }))
            toggleRow(title: language.tr("profile.settings.privacy.share"), subtitle: language.tr("profile.settings.privacy.shareSub"), isOn: Binding(get: { viewModel.profile.privacy.share }, set: { viewModel.profile.privacy.share = $0 }))
            toggleRow(title: language.tr("profile.settings.privacy.discoverable"), subtitle: language.tr("profile.settings.privacy.discoverableSub"), isOn: $viewModel.profile.discoverable)

            HStack(spacing: 8) {
                Button {
                    Task { exportURL = await viewModel.exportDataFileURL() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle").font(.system(size: 12))
                        Text(language.tr("profile.settings.privacy.exportBtn")).font(.montserrat(.bold, size: 11.5))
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
                        Text(language.tr("profile.settings.privacy.deleteBtn")).font(.montserrat(.bold, size: 11.5))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(Color(hex: "c0392b"), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .confirmationDialog(language.tr("profile.deleteModal.title"), isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                    Button(language.tr("profile.deleteModal.confirm"), role: .destructive) {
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
        settingsNoPanelRow(icon: "globe", gradient: [Color(hex: "38bdf8"), Color(hex: "0284c7")], title: language.tr("profile.settings.language.title"), subtitle: language.tr("profile.settings.language.subtitle")) {
            Picker("", selection: Binding(get: { viewModel.profile.language ?? "en" }, set: { viewModel.profile.language = $0 })) {
                ForEach(ProfileViewModel.availableLanguages, id: \.0) { code, label in
                    Text(label).tag(code)
                }
            }
            .onChange(of: viewModel.profile.language) {
                if let language = viewModel.profile.language {
                    LanguageManager.shared.selectLanguage(language)
                }
                Task { await viewModel.save() }
            }
        }
    }

    private var temperatureRow: some View {
        settingsNoPanelRow(icon: "thermometer.medium", gradient: [Color(hex: "fb923c"), Color(hex: "ea580c")], title: language.tr("profile.settings.tempUnit.title"), subtitle: language.tr("profile.settings.tempUnit.subtitle")) {
            Picker("", selection: Binding(get: { viewModel.profile.tempUnit ?? "F" }, set: { viewModel.profile.tempUnit = $0 })) {
                Text("°F").tag("F")
                Text("°C").tag("C")
            }
            .onChange(of: viewModel.profile.tempUnit) {
                if let unit = viewModel.profile.tempUnit {
                    TempUnitManager.shared.selectUnit(unit)
                }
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
            faqItem(q: language.tr("profile.faq.q1"), a: language.tr("profile.faq.a1"))
            faqItem(q: language.tr("profile.faq.q2"), a: language.tr("profile.faq.a2"))
            faqItem(q: language.tr("profile.faq.q3"), a: language.tr("profile.faq.a3"))
            faqItem(q: language.tr("profile.faq.q4"), a: language.tr("profile.faq.a4")) {
                Button(language.tr("profile.support.openBtn")) { showContactSupport = true }
                    .font(.montserrat(.bold, size: 11.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Brand.green, in: RoundedRectangle(cornerRadius: 9))
                    .buttonStyle(.plain)
            }
        }
    }

    private func faqItem(q: String, a: String, @ViewBuilder extra: @escaping () -> some View = { EmptyView() }) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                Text(a).font(.montserrat(size: 11.5)).foregroundStyle(Brand.textSecondary)
                extra()
            }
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
}

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Verbatim port of profile.html's location SVG path
/// (`M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0118 0z`, viewBox 24x24) plus its
/// hollow center ring (`circle cx="12" cy="10" r="3"`) - stroked only, no
/// fill, matching the web markup exactly.
/// Shared with HeroCardView on Home, which shows the same destination row —
/// not private for that reason.
struct LocationPinIcon: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * scale, y: y * scale) }

        var path = Path()
        path.move(to: pt(21, 10))
        path.addCurve(to: pt(12, 23), control1: pt(21, 17), control2: pt(12, 23))
        path.addCurve(to: pt(3, 10), control1: pt(12, 23), control2: pt(3, 17))
        path.addArc(center: pt(12, 10), radius: 9 * scale, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.closeSubpath()

        path.addEllipse(in: CGRect(x: pt(9, 7).x, y: pt(9, 7).y, width: 3 * scale * 2, height: 3 * scale * 2))
        return path
    }
}

/// Wraps travel-style tag chips onto multiple lines - same implementation
/// as PackingListView/TravelerDetailView's own (duplicated per this
/// project's convention rather than shared, since each is `private`).
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX, y: CGFloat = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Port of profile.html's .cta-banner-icon SVG - a rounded square outline,
/// a circle (lens), and a small dot (flash), drawn directly rather than
/// relying on an SF Symbol (Apple doesn't ship brand logos as symbols).
private struct InstagramGlyph: View {
    var body: some View {
        GeometryReader { geo in
            // `side` is the drawn glyph, already inset — the inset has to be
            // subtracted here rather than added back as .padding() afterwards.
            // Padding applied after .frame(side) grew the view past the
            // GeometryReader's own bounds, and since a GeometryReader lays its
            // content out top-leading, the overflow all landed on one side and
            // the glyph sat low and right of the green box's centre.
            let inset = min(geo.size.width, geo.size.height) * 0.06
            let side = min(geo.size.width, geo.size.height) - inset * 2
            let lineWidth = side * 0.09
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.22)
                    .stroke(Brand.green2, lineWidth: lineWidth)
                Circle()
                    .stroke(Brand.green2, lineWidth: lineWidth)
                    .frame(width: side * 0.46, height: side * 0.46)
                Circle()
                    .fill(Brand.green2)
                    .frame(width: side * 0.09, height: side * 0.09)
                    .offset(x: side * 0.22, y: -side * 0.22)
            }
            .frame(width: side, height: side)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

#Preview {
    ProfileView()
}
