import SwiftUI
import UIKit

struct HomeView: View {
    @Environment(TabRouter.self) private var tabRouter
    @State private var viewModel = HomeViewModel()
    @State private var showingNotifications = false
    @State private var language = LanguageManager.shared
    @Environment(AppState.self) private var appState
    @State private var refreshCoalescer = RefreshCoalescer()
    /// The delete confirmation belongs here, not on the card. A card is a
    /// LazyVGrid cell that gets rebuilt whenever the trip list reloads,
    /// and the rebuild tore the dialog down in the same frame it was
    /// asked for — the bin button fired and nothing appeared.
    @State private var tripPendingDelete: OwnedTrip?

    var body: some View {
        @Bindable var tabRouter = tabRouter
        return NavigationStack(path: $tabRouter.homePath) {
            Group {
                if viewModel.isLoading && viewModel.trips.isEmpty {
                    homeLoadingState
                } else {
                    content
                }
            }
            .background(Brand.bg)
            /* Declared on the stack's root, so it also serves pushes made
               from screens already on the stack (TripOverviewView's "Full
               Packing List"). */
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .tripOverview(let id):
                    if let trip = viewModel.trip(withId: id) {
                        TripOverviewView(trip: trip)
                    }
                case .packingList(let id):
                    if let trip = viewModel.trip(withId: id) {
                        PackingListView(trip: trip)
                    }
                case .newTrip:
                    NewTripView(onTripCreated: { Task { await viewModel.load() } })
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbarBackground(Brand.bg, for: .navigationBar)
            .sheet(isPresented: $showingNotifications) { NotificationsView() }
            .task {
                await viewModel.load()
                // Whatever the outcome, the splash has waited long enough —
                // this is the moment there is something on screen to show.
                appState.initialContentReady = true
            }
            .refreshable { await viewModel.load() }
            /* An alert, not a confirmationDialog. On iOS 26 a dialog
               renders as a small translucent popover floating wherever
               it lands — in testing, halfway up the screen over Explore
               Destinations, nowhere near the trash that opened it, with
               the Cancel button not visibly drawn. For a destructive
               action that is the wrong shape: you cannot tell what you
               are deleting or how to back out. An alert is centred,
               opaque, and shows both buttons. */
            .alert(
                language.tr("dash.confirm.deleteTitle"),
                isPresented: .init(get: { tripPendingDelete != nil }, set: { if !$0 { tripPendingDelete = nil } }),
                presenting: tripPendingDelete
            ) { owned in
                Button(language.tr("dash.confirm.deleteOk"), role: .destructive) {
                    Task { await viewModel.deleteOrLeaveTrip(owned) }
                }
                Button(language.tr("profile.deleteModal.cancel"), role: .cancel) {}
            }
            /* Every tab stays mounted, so `.task` fires once per launch and
               the progress ring would otherwise still show the number it
               read at startup. Coalesced so a run of checkboxes is one
               refresh, not one per tap. */
            .onReceive(NotificationCenter.default.publisher(for: .packingStateDidChange)) { _ in
                refreshCoalescer.schedule { await viewModel.load() }
            }
        }
        /* On the stack, NOT on the Group the delete confirmation sits on.
           Two .alert modifiers applied to the same view do not both work —
           SwiftUI keeps the outermost and the inner one never presents. For
           a while this one silently ate the delete confirmation: the bin
           fired, tripPendingDelete was set, and no alert appeared. It only
           started when the confirmation became an .alert; as a
           .confirmationDialog it was a different modifier and the two
           coexisted. Keep them on separate views. */
        .alert("Error", isPresented: .init(get: { viewModel.errorMessage != nil }, set: { _ in viewModel.errorMessage = nil })) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    /// Branded loading state for the ~1s window while trips/profile/
    /// weather are fetched - a bare system ProgressView on Brand.bg
    /// (eef1f5, very nearly white) read as a jarring blank/white flash
    /// right after the splash screen's full-bleed photo, even though it
    /// technically isn't pure white.
    private var homeLoadingState: some View {
        VStack(spacing: 14) {
            Image("LaunchIcon")
                .resizable().scaledToFit()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            ProgressView().tint(Brand.green)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Each section below gets an explicit, concrete width (geo.size.width
    /// minus the 16pt side margins) applied directly to IT, before the
    /// outer VStack aggregates them and before padding wraps the whole
    /// thing. This is deliberate, not redundant: `.frame(maxWidth: .infinity)`
    /// on a card only expands to fill space it's actually PROPOSED - when
    /// no firm proposal reaches it (which is what was happening here,
    /// confirmed by reproducing it), it can report an enormous ideal size
    /// instead of its content's size. A frame constraint applied AFTER
    /// the fact (e.g. on the outer padded VStack) only clips whatever that
    /// oversized child already decided to be, and since the clip boundary
    /// always lands well inside the oversized content, the trailing margin
    /// never actually appears - which is exactly the bug this replaces.
    /// Giving each section its own firm width up front prevents the
    /// oversized measurement from ever happening.
    private var content: some View {
        GeometryReader { geo in
            let contentWidth = geo.size.width - 32
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header.frame(width: contentWidth, alignment: .leading)
                    bento(width: contentWidth)
                    popularSection.frame(width: contentWidth, alignment: .leading)
                    exploreSection.frame(width: contentWidth, alignment: .leading)
                    tripsSection.frame(width: contentWidth, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 88)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr(viewModel.timeOfDay.greetingKey))
                        .font(.blauerNue(.heavy, size: 20))
                        .foregroundStyle(Brand.textPrimary)
                    HStack(spacing: 6) {
                        Text(viewModel.firstName)
                            .font(.montserrat(.bold, size: 22))
                            .foregroundStyle(Brand.green)
                        greetingIcon
                    }
                }
                Spacer()
                HStack(spacing: 12) {
                    Button { tabRouter.selected = .profile } label: {
                        avatar
                    }
                    Button { showingNotifications = true } label: {
                        Image(systemName: "bell")
                            .font(.system(size: 18))
                            .foregroundStyle(Brand.textSecondary)
                            .frame(width: 46, height: 46)
                            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
                    }
                }
            }
        }
    }

    @ViewBuilder private var greetingIcon: some View {
        if let url = Bundle.main.url(forResource: viewModel.timeOfDay.iconName, withExtension: "png"),
           let data = try? Data(contentsOf: url), let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 34, height: 34)
        }
    }

    static func initials(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace)
            .prefix(2)
            .compactMap { $0.first.map { String($0).uppercased() } }
            .joined()
    }

    @ViewBuilder private var avatar: some View {
        Group {
            if let data = viewModel.avatarImageData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                // One initial per word, capped at two: "Alex" -> "A",
                // "Alex Stoliarchuk" -> "AS". prefix(2) took two letters off
                // whatever string it was given, so a single first name came
                // out as "AL" instead of an initial.
                Text(Self.initials(viewModel.fullName))
                    .font(.blauerNue(.heavy, size: 15))
                    .foregroundStyle(Brand.navy)
            }
        }
        .frame(width: 46, height: 46)
        .background(Color(hex: "b4dccd").opacity(0.88))
        .clipShape(Circle())
        .overlay(Circle().stroke(Brand.border, lineWidth: 1.5))
    }

    // MARK: Bento

    private func bento(width: CGFloat) -> some View {
        VStack(spacing: 10) {
            NavigationLink(value: currentTripRoute) {
                // width is passed INTO HeroCardView, not applied from out
                // here - NavigationLink's own label measurement pass is
                // what was letting HeroCardView's AsyncImage report a huge
                // ideal width in the first place, and an outer `.frame()`
                // only clips the already-rendered pixels after this
                // view's own clipShape decisions (made against that wrong
                // width) are already baked in.
                HeroCardView(
                    trip: viewModel.currentTrip?.trip,
                    isPast: viewModel.currentTrip.map { viewModel.isPast($0.trip) } ?? false,
                    daysLabel: "",
                    width: width
                )
            }
            .buttonStyle(.plain)

            ProgressCardView(pct: viewModel.heroPct, packed: viewModel.heroPackedCount, total: viewModel.heroTotalSuggested)
                .frame(width: width, alignment: .leading)

            WeatherCardView(destination: viewModel.currentTrip?.trip.destination, weather: viewModel.weather)
                .frame(width: width, alignment: .leading)

            NavigationLink(value: currentTripRoute) {
                VideoCardView(videoURL: viewModel.videoURL, destination: viewModel.currentTrip?.trip.destination, width: width)
            }
            .buttonStyle(.plain)
        }
    }

    /// The hero and the video card both open the active trip, or fall
    /// through to New Trip when there isn't one yet.
    private var currentTripRoute: HomeRoute {
        viewModel.currentTrip.map { .tripOverview($0.trip.id) } ?? .newTrip
    }

    // MARK: Others Also Packed

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(language.tr("dash.section.othersPacked"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(viewModel.popularItems, id: \.name) { item in
                        PopularChipView(item: item)
                    }
                }
            }
        }
    }

    // MARK: Explore Destinations

    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(language.tr("dash.section.explore"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.exploreDestinations) { dest in
                        ExploreCardView(destination: dest)
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: Your Trips

    private var tripsSection: some View {
        Group {
            if !viewModel.trips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader(language.tr("dash.section.yourTrips"))
                    LazyVGrid(columns: [GridItem(.flexible())], spacing: 14) {
                        ForEach(viewModel.sortedTrips) { owned in
                            // The card owns its own NavigationLink now, so
                            // that its Share and delete controls can sit
                            // outside it and actually receive taps.
                            TripGridCardView(
                                owned: owned,
                                isActive: owned.id == viewModel.currentTrip?.id,
                                isPast: viewModel.isPast(owned.trip),
                                daysLabel: daysLabel(for: owned.trip),
                                onDeleteRequested: { tripPendingDelete = owned },
                                onSelectRequested: { Task { await viewModel.makeCurrent(owned) } }
                            )
                        }
                    }
                }
            }
        }
    }

    private func daysLabel(for trip: Trip) -> String {
        if viewModel.isPast(trip) { return language.tr("dash.tripCard.pastTripDays") }
        guard let days = viewModel.daysAway(trip) else { return "" }
        if days > 0 { return language.tr("dash.tripCard.daysAway", ["days": "\(days)"]) }
        if days == 0 { return language.tr("dash.tripCard.today") }
        return language.tr("dash.tripCard.underway")
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.blauerNue(.heavy, size: 17)).foregroundStyle(Brand.textPrimary)
            Rectangle().fill(Brand.border).frame(height: 1)
        }
    }
}

#Preview {
    HomeView()
}
