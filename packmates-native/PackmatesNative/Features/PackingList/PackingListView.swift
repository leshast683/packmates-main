import SwiftUI
import UIKit

/// Port of packing-list.html's mobile layout (`.pl-*` rules under the
/// `max-width:640px`/`768px` media queries) — the desktop progress bar
/// (`.pl-progress-wrap`) is `display:none` below 768px, replaced by
/// PackingStatsBar's Packed/Total/Remaining row, which is what this
/// screen uses too.
struct PackingListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: PackingListViewModel
    @State private var searchText = ""
    @State private var filter: Filter = .all
    @State private var showingAddItem = false
    @State private var showingShare = false
    @State private var language = LanguageManager.shared

    enum Filter: String, CaseIterable {
        case all, notPacked, packed
        var titleKey: String {
            switch self {
            case .all: "pack.filter.all"
            case .notPacked: "pack.filter.toPack"
            case .packed: "pack.filter.packed"
            }
        }
    }

    init(trip: Trip) {
        _viewModel = State(initialValue: PackingListViewModel(trip: trip))
    }

    @State private var joinedName: String?
    @State private var joinedDismissTask: Task<Void, Never>?

    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView()
            } else {
                content
            }
        }
        .background(Brand.bg)
        /* "Alex joined collaborative mode" — the standing bar below only
           ever says who IS here, so someone arriving mid-session produced
           no signal at all; you'd just notice the bar had changed. Web
           announces the arrival, so this does too. */
        .overlay(alignment: .top) {
            if let name = joinedName {
                Text(language.tr("pack.collab.joined", ["name": name]))
                    .font(.montserrat(.semibold, size: 12.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Brand.tealA, in: Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: joinedName)
        .onChange(of: viewModel.collab.othersPresent) { previous, current in
            // Only genuinely NEW peers; presence also republishes on
            // reconnect, and re-announcing the same person would make the
            // toast fire on every blip.
            let before = Set(previous.map(\.userId))
            guard let arrival = current.first(where: { !before.contains($0.userId) }) else { return }
            joinedName = arrival.name
            joinedDismissTask?.cancel()
            joinedDismissTask = Task {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                joinedName = nil
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.load() }
        // Separate from load(): reading stored hints is a plain SELECT that
        // must never delay or block the list itself appearing. It also
        // refines once, silently, if this trip has none yet.
        .task { await viewModel.loadAiHints() }
        .task {
            if let userId = try? await supabase.auth.session.user.id {
                LastTripStore.set(viewModel.trip.id, userId: userId)
            }
        }
        .onDisappear { viewModel.stopCollaboration() }
        .sheet(isPresented: $showingAddItem) { addItemSheet }
        .sheet(isPresented: $showingShare) { shareSheet }
    }

    // MARK: Content

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                cityBanner
                header
                PackingStatsBar(packed: viewModel.packedCount, total: viewModel.totalCount)
                /* Shown whenever the trip is shared, not only while
                   someone else happens to be online — web does the same
                   and falls back to the member list, so the bar stopped
                   existing on native for most of a session. */
                if !viewModel.collab.othersPresent.isEmpty || !viewModel.tripMateNames.isEmpty {
                    collabRow
                }
                filtersAndSearch
                adaptedBadgesRow
                categorySections
                emptyStateIfNeeded
                finishBar
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 110)
        }
        // The city photo runs to the very top of the screen, behind the
        // status bar, matching the trip overview's banner. Without this the
        // ScrollView stops at the safe area and the page opens on a strip of
        // background above the photo. cityBanner cancels the padding above.
        .ignoresSafeArea(edges: .top)
    }

    // MARK: Destination photo banner

    /// Port of packing-list.js's #cityBanner — a diagonally-clipped hero
    /// photo using the trip's own imageUrl (NewTripViewModel/
    /// HomeViewModel's Pexels backfill already guarantee one exists for
    /// any trip created or opened on a recent build).
    private var cityBanner: some View {
        Group {
            if let urlString = viewModel.trip.imageUrl, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Color(hex: "1a2634")
                    }
                }
                // Taller than it was (170) because it now also covers the
                // status-bar area it sits behind.
                .frame(height: 225)
                .frame(maxWidth: .infinity)
                .clipShape(DiagonalBannerClip())
                .overlay(
                    LinearGradient(
                        colors: [.black.opacity(0.05), .black.opacity(0.55)],
                        startPoint: .top, endPoint: .bottom
                    )
                    .clipShape(DiagonalBannerClip())
                )
                // Cancels the enclosing VStack's 16pt side and top padding so
                // the photo is genuinely full-bleed and starts at y=0.
                .padding(.horizontal, -16)
                .padding(.top, -16)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(language.tr("pack.pageTitle", ["destination": viewModel.trip.destination]))
                    .font(.blauerNue(.heavy, size: 19)).foregroundStyle(Brand.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Button { showingShare = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill").font(.system(size: 9))
                        Text(language.tr("pack.share")).font(.montserrat(.bold, size: 11))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(
                        LinearGradient(colors: [Color(hex: "7cc63e"), Brand.green], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
                }
                Spacer()
            }
            Text(headerSubtitle)
                .font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)

            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                        Text(language.tr("pack.backToTrip")).font(.montserrat(.bold, size: 12))
                    }
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1.5))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    showingAddItem = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                        Text(language.tr("pack.addItem")).font(.montserrat(.bold, size: 12))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(Brand.green, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var headerSubtitle: String {
        guard viewModel.totalCount > 0 else { return language.tr("pack.loading") }
        let pct = Int((Double(viewModel.packedCount) / Double(viewModel.totalCount) * 100).rounded())
        return "\(viewModel.packedCount) of \(viewModel.totalCount) packed · \(pct)%"
    }

    private var collabRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.2.fill").font(.system(size: 11)).foregroundStyle(Brand.tealA)
            Text(collabLabel).font(.montserrat(size: 12)).foregroundStyle(Brand.tealA)
            Spacer()

            /* The manual catch-up, same as web's "Update collaborative
               list". The live channel only delivers while both people are
               in the list at the same moment — for two people packing for
               one trip that's almost never, so without this there was no
               way to see what a trip-mate had already packed. */
            Button {
                Task { await viewModel.syncSharedPackState() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Brand.tealA)
                    .rotationEffect(.degrees(viewModel.isSyncingShared ? 360 : 0))
                    .animation(
                        viewModel.isSyncingShared
                            ? .linear(duration: 0.7).repeatForever(autoreverses: false)
                            : .default,
                        value: viewModel.isSyncingShared
                    )
                    .frame(width: 22, height: 22)
                    .background(Brand.tealA.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSyncingShared)
            .accessibilityLabel(language.tr("pack.collab.refreshTitle"))

            Circle().fill(Brand.tealA).frame(width: 7, height: 7)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Brand.tealA.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Brand.tealA.opacity(0.3), lineWidth: 1))
    }

    private var collabLabel: String {
        let others = viewModel.collab.othersPresent
        if others.count == 1 { return language.tr("pack.collab.oneHere", ["name": others[0].name]) }
        if others.count > 1 { return language.tr("pack.collab.manyHere", ["count": "\(others.count)"]) }
        // Nobody live: say who the trip is shared with instead of vanishing.
        let names = viewModel.tripMateNames
        guard !names.isEmpty else { return language.tr("pack.collab.together") }
        return language.tr("pack.collab.sharedWith", ["names": names.joined(separator: ", ")])
    }

    // MARK: Filters + search

    private var filtersAndSearch: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Button {
                        filter = f
                    } label: {
                        Text(language.tr(f.titleKey))
                            .font(.montserrat(.bold, size: 12))
                            .foregroundStyle(filter == f ? .white : Brand.textTertiary)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(filter == f ? Brand.tealA : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1.5))

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Brand.textTertiary)
                TextField(language.tr("pack.searchPlaceholder"), text: $searchText).font(.montserrat(size: 13))
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1.5))
        }
    }

    // MARK: Category sections

    private func filteredItems(_ items: [PackingListViewModel.DisplayItem]) -> [PackingListViewModel.DisplayItem] {
        items.filter { item in
            switch filter {
            case .all: break
            case .notPacked: if item.packed { return false }
            case .packed: if !item.packed { return false }
            }
            guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
            return item.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var categorySections: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.itemsByCategory, id: \.category) { group in
                let items = filteredItems(group.items)
                if !items.isEmpty {
                    categoryCard(category: group.category, items: items)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func categoryCard(category: PackingCategory, items: [PackingListViewModel.DisplayItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Text(categoryTitle(category).uppercased())
                    .font(.montserrat(.bold, size: 10.5)).tracking(1.2)
                    .foregroundStyle(category == .aiSuggested ? Brand.navyDeep : Brand.textSecondary)
                /* The "Just in case" shelf is the one section nothing on it
                   was required — the chip says so plainly, rather than
                   relying on a reader knowing what the heading means. */
                if category == .aiSuggested {
                    Text(language.tr("packing.aiChip"))
                        .font(.montserrat(.bold, size: 8.5)).tracking(0.4)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Brand.green, in: Capsule())
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Brand.bg)
            .overlay(alignment: .bottom) { Rectangle().fill(Brand.border).frame(height: 1) }

            VStack(spacing: 2) {
                ForEach(items) { item in
                    itemRow(item)
                }
            }
            .padding(6)
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    /// The AI section's header carries the destination ("For Lisbon"), so it
    /// interpolates rather than using the bare key every other category does.
    private func categoryTitle(_ category: PackingCategory) -> String {
        language.tr(category.translationKey)
    }

    private func itemRow(_ item: PackingListViewModel.DisplayItem) -> some View {
        HStack(spacing: 12) {
            Button { viewModel.togglePacked(item) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(item.packed ? Brand.green : Brand.surface)
                        .frame(width: 20, height: 20)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(item.packed ? Brand.green : Brand.border, lineWidth: 2))
                    if item.packed {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    }
                }
            }
            .buttonStyle(.plain)

            Button { viewModel.togglePacked(item) } label: {
                iconView(for: item)
                    .frame(width: 34, height: 34)
                    .padding(8)
                    .background(genderIconBackground(for: item), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(genderIconBorder(for: item) ?? Brand.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(language.itemName(item.name))
                    .font(.montserrat(.medium, size: 13.5))
                    .foregroundStyle(item.packed ? Brand.textTertiary : Brand.textPrimary)
                    .strikethrough(item.packed)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(language.tr("pack.quantity")) \(item.qty)").font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
                    Text((item.packed ? language.tr("pack.status.packed") : language.tr("pack.filter.toPack")).uppercased())
                        .font(.montserrat(.bold, size: 8.5)).tracking(0.3)
                        .foregroundStyle(item.packed ? Brand.greenDark : Color(hex: "b45309"))
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(
                            (item.packed ? Brand.green : Color(hex: "f59e0b")).opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 5)
                        )
                }
            }

            Spacer()

            HStack(spacing: 10) {
                Button { viewModel.decrementQty(item) } label: {
                    Image(systemName: "minus").font(.system(size: 10, weight: .bold)).foregroundStyle(Brand.textSecondary)
                }
                Button { viewModel.incrementQty(item) } label: {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(Brand.textSecondary)
                }
                // Visible delete, matching packing-list.js's always-shown
                // red dismiss-btn next to the qty steppers - swipeActions
                // below still works too, this just doesn't require the
                // user to discover a swipe gesture to find it.
                Button { viewModel.dismiss(item) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(hex: "c0392b"))
                        .frame(width: 18, height: 18)
                        .background(Color(hex: "fdecea"), in: Circle())
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .opacity(item.packed ? 0.6 : 1)
        .contentShape(Rectangle())
        .swipeActions {
            Button(role: .destructive) { viewModel.dismiss(item) } label: {
                Label(language.tr("pack.deleteItem"), systemImage: "trash")
            }
        }
    }

    /// Port of packing-list.js's itemGender computation
    /// (getItemGender(cat, name) || getIconGenderMark(name, userGender)) -
    /// nil for a custom item or one suggested to everyone.
    private func itemGender(for item: PackingListViewModel.DisplayItem) -> Gender? {
        guard !item.isCustom, item.category != .aiSuggested else { return nil }
        return PackingListEngine.itemGender(category: item.category, name: item.name)
            ?? PackingListEngine.iconGenderMark(name: item.name, userGender: viewModel.userGender)
    }

    private func genderIconBackground(for item: PackingListViewModel.DisplayItem) -> Color {
        switch itemGender(for: item) {
        case "male": Color(hex: "3b82f6").opacity(0.12)
        case "female": Color(hex: "ec4899").opacity(0.1)
        default: Brand.bg
        }
    }

    private func genderIconBorder(for item: PackingListViewModel.DisplayItem) -> Color? {
        switch itemGender(for: item) {
        case "male": Color(hex: "3b82f6").opacity(0.25)
        case "female": Color(hex: "ec4899").opacity(0.22)
        default: nil
        }
    }

    @ViewBuilder
    private func iconView(for item: PackingListViewModel.DisplayItem) -> some View {
        // An AI-added item has no ItemDatabase entry, so PackingIconNames.lookup
        // ("Category::Name::Gender") can't resolve it. The server made the model
        // pick a PACKING_ICONS key from the set that has bundled artwork on BOTH
        // clients, so byIconKey always hits.
        let assetName = item.aiIcon.flatMap { PackingIconNames.byIconKey[$0] }
            ?? (item.isCustom
                ? PackingIcons.assetNameForCustomItem(item.name)
                : PackingIcons.assetName(category: item.category, name: item.name, gender: viewModel.userGender))
        if let assetName, let uiImage = UIImage(named: assetName) {
            Image(uiImage: uiImage).resizable().scaledToFit()
        } else {
            Image(systemName: "bag.fill").foregroundStyle(Brand.textTertiary)
        }
    }

    @ViewBuilder private var emptyStateIfNeeded: some View {
        if viewModel.totalCount == 0 {
            VStack(spacing: 10) {
                Text("🧳").font(.system(size: 40))
                Text(language.tr("packing.empty.title")).font(.montserrat(.bold, size: 15)).foregroundStyle(Brand.textPrimary)
                Text(language.tr("packing.empty.subtitle"))
                    .font(.montserrat(size: 12)).foregroundStyle(Brand.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 50)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Brand.border, style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
            )
        }
    }

    // MARK: Finish bar

    private var finishBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(viewModel.isFinished ? language.tr("pack.finish.completeTitle") : language.tr("pack.finish.readyTitle"))
                    .font(.blauerNue(.heavy, size: 13.5)).foregroundStyle(Brand.textPrimary)
                Text(viewModel.isFinished ? "Tap to reopen and keep editing" : language.tr("pack.finish.readySub"))
                    .font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
                    .lineLimit(2)
            }
            Spacer()
            Button { viewModel.toggleFinished() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                    Text(viewModel.isFinished ? "Reopen" : language.tr("pack.finish.finishBtn")).font(.montserrat(.bold, size: 12))
                }
                .foregroundStyle(viewModel.isFinished ? Brand.textSecondary : .white)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(
                    viewModel.isFinished ? AnyShapeStyle(Brand.surface) : AnyShapeStyle(LinearGradient(colors: [Color(hex: "7cc63e"), Brand.green], startPoint: .leading, endPoint: .trailing)),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay {
                    if viewModel.isFinished {
                        RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1.5))
    }

    // MARK: Add Item sheet

    private var addItemSheet: some View {
        NavigationStack {
            Form {
                Section(language.tr("pack.itemName")) {
                    TextField(language.tr("pack.itemNamePlaceholder"), text: $viewModel.newCustomItemName)
                    Picker(language.tr("pack.category"), selection: $viewModel.newCustomItemCategory) {
                        ForEach(PackingCategory.userSelectable, id: \.self) { category in
                            Text(language.tr(category.translationKey)).tag(category)
                        }
                    }
                }
            }
            .navigationTitle(language.tr("pack.addItem"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("profile.deleteModal.cancel")) { showingAddItem = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.tr("pack.addItem")) {
                        viewModel.addCustomItem()
                        showingAddItem = false
                    }
                    .disabled(viewModel.newCustomItemName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: Share sheet

    private var inviteCode: String {
        viewModel.trip.inviteCode ?? viewModel.trip.id
    }

    /// Same joinTrip.html link the web app's Share modal builds
    /// (packing-list.js's _buildShareUrl()) - iOS doesn't have its own
    /// join-by-link screen yet, so sharing this exact URL is what lets a
    /// recipient actually join the same trip (via the web join flow);
    /// once they're a real trip_members row, the trip shows up for them
    /// on iOS too, same backend either way.
    private var shareURL: String {
        "https://packmatesai.com/joinTrip.html?code=\(inviteCode.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? inviteCode)"
    }

    @State private var showingCopiedToast = false

    private var shareSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Text(language.tr("pack.share.modalTitle").uppercased())
                    .font(.montserrat(.bold, size: 15)).tracking(0.5)
                    .foregroundStyle(Brand.textPrimary)
                Spacer()
                Button { showingShare = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Brand.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Brand.bg, in: RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(.bottom, 18)

            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 28)).foregroundStyle(Brand.green)
                .padding(.bottom, 14)

            Text(language.tr("pack.share.desc"))
                .font(.montserrat(size: 12.5)).foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 20)

            Button {
                UIPasteboard.general.string = shareURL
                showingCopiedToast = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    showingCopiedToast = false
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "doc.on.doc").font(.system(size: 13, weight: .semibold))
                    Text(language.tr("pack.share.copy")).font(.montserrat(.bold, size: 13))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Brand.tealA, in: RoundedRectangle(cornerRadius: 10))
            }
            if showingCopiedToast {
                Text(language.tr("pack.share.copied")).font(.montserrat(size: 11.5)).foregroundStyle(Brand.green)
                    .padding(.top, 6)
            }

            Text(language.tr("pack.share.or"))
                .font(.montserrat(.semibold, size: 11.5)).foregroundStyle(Brand.textTertiary)
                .padding(.vertical, 12)

            ShareLink(item: URL(string: shareURL) ?? URL(string: "https://packmatesai.com")!) {
                HStack(spacing: 7) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .semibold))
                    Text(language.tr("pack.share.via")).font(.montserrat(.bold, size: 13))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Brand.green, in: RoundedRectangle(cornerRadius: 10))
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle").font(.system(size: 12)).foregroundStyle(Brand.textTertiary)
                Text(language.tr("pack.share.syncInfo"))
                    .font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
            }
            .padding(.top, 18)
        }
        .padding(24)
        .presentationDetents([.height(440)])
    }

    // MARK: Adapted-for-your-trip badges

    private struct Badge: Identifiable {
        let id = UUID()
        let bundledIconName: String
        let label: String
    }

    /// Port of packing-list.js's profileBadges array — same weather-then-
    /// activity order and the exact same bundled icon files web uses
    /// (img/weather_*.png, img/activity_*.png), built from the same
    /// TripProfile the suggestion engine itself uses, so this row can
    /// never show a flag that isn't actually driving what's on the list
    /// below it.
    private var adaptedBadges: [Badge] {
        let p = viewModel.profile
        var badges: [Badge] = []
        if p.hot             { badges.append(Badge(bundledIconName: "weather_warm", label: language.tr("pack.badge.warm"))) }
        if p.cold            { badges.append(Badge(bundledIconName: "weather_cold", label: language.tr("pack.badge.cold"))) }
        if p.snowy           { badges.append(Badge(bundledIconName: "weather_snowy", label: language.tr("pack.badge.snowy"))) }
        if p.rainy           { badges.append(Badge(bundledIconName: "weather_rainy", label: language.tr("pack.badge.rainy"))) }
        if p.windy           { badges.append(Badge(bundledIconName: "weather_windy", label: language.tr("pack.badge.windy"))) }
        if p.beach           { badges.append(Badge(bundledIconName: "activity_beach", label: language.tr("pack.badge.beach"))) }
        if p.ski             { badges.append(Badge(bundledIconName: "activity_snowsports", label: language.tr("pack.badge.ski"))) }
        if p.hiking          { badges.append(Badge(bundledIconName: "activity_hiking", label: language.tr("pack.badge.hiking"))) }
        if p.camping         { badges.append(Badge(bundledIconName: "activity_camping", label: language.tr("pack.badge.camping"))) }
        if p.swimming        { badges.append(Badge(bundledIconName: "activity_swimming", label: language.tr("pack.badge.swimming"))) }
        if p.gym             { badges.append(Badge(bundledIconName: "activity_gym", label: language.tr("pack.badge.gym"))) }
        if p.business        { badges.append(Badge(bundledIconName: "activity_business", label: language.tr("pack.badge.business"))) }
        if p.nightOut        { badges.append(Badge(bundledIconName: "activity_nightout", label: language.tr("pack.badge.nightOut"))) }
        if p.baby            { badges.append(Badge(bundledIconName: "activity_baby", label: language.tr("pack.badge.baby"))) }
        if p.themePark       { badges.append(Badge(bundledIconName: "activity_themepark", label: language.tr("pack.badge.themePark"))) }
        if p.festival        { badges.append(Badge(bundledIconName: "activity_festival", label: language.tr("pack.badge.festival"))) }
        if p.roadTrip        { badges.append(Badge(bundledIconName: "activity_roadtrip", label: language.tr("pack.badge.roadTrip"))) }
        if p.citySightseeing { badges.append(Badge(bundledIconName: "activity_sightseeing", label: language.tr("pack.badge.sightseeing"))) }
        if p.dining          { badges.append(Badge(bundledIconName: "activity_dining", label: language.tr("pack.badge.dining"))) }
        if p.cruise          { badges.append(Badge(bundledIconName: "activity_cruise", label: language.tr("pack.badge.cruise"))) }
        return badges
    }

    @ViewBuilder
    private var adaptedBadgesRow: some View {
        if !adaptedBadges.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(language.tr("pack.adaptedForTrip").uppercased())
                    .font(.montserrat(.heavy, size: 9.5)).tracking(1.1)
                    .foregroundStyle(Brand.textTertiary)
                FlowLayout(spacing: 6) {
                    ForEach(adaptedBadges) { badgeChip($0) }
                }
            }
            .padding(14)
            .background(
                LinearGradient(colors: [Brand.green.opacity(0.07), Brand.tealA.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.green.opacity(0.18), lineWidth: 1))
        }
    }

    private func badgeChip(_ badge: Badge) -> some View {
        HStack(spacing: 6) {
            if let uiImage = Self.bundledImage(badge.bundledIconName) {
                Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 26, height: 26)
            }
            Text(badge.label).font(.montserrat(.bold, size: 11)).foregroundStyle(Brand.textSecondary)
        }
        .padding(.leading, 4).padding(.trailing, 11).padding(.vertical, 4)
        .background(Brand.surface, in: Capsule())
        .overlay(Capsule().stroke(Brand.border, lineWidth: 1))
    }

    private static var imageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        imageCache[name] = image
        return image
    }
}

/// Mimics the web banner's clip-path: polygon(0 0, 100% 0, 100% 78%, 0 100%).
private struct DiagonalBannerClip: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.78))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Simple flex-wrap equivalent for the badge chips — same approach as
/// TravelerDetailView's own FlowLayout (kept separate/private per-file
/// rather than shared, since each is a ~15-line Layout with no other call
/// sites to justify a common module).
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
