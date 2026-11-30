import SwiftUI

struct HomeView: View {
    @Environment(TabRouter.self) private var tabRouter
    @State private var viewModel = HomeViewModel()
    @State private var showingNotifications = false
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.trips.isEmpty {
                    ProgressView()
                } else {
                    content
                }
            }
            .background(Brand.bg)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(height: 0) }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingNotifications) { NotificationsView() }
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .alert("Error", isPresented: .init(get: { viewModel.errorMessage != nil }, set: { _ in viewModel.errorMessage = nil })) {
                Button("OK") {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                statsRow
                bento
                popularSection
                exploreSection
                tripsSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.timeOfDay.greeting)
                        .font(.montserrat(.bold, size: 20))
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
                    Button { showingNotifications = true } label: {
                        Image(systemName: "bell")
                            .font(.system(size: 18))
                            .foregroundStyle(Brand.textSecondary)
                            .frame(width: 46, height: 46)
                            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
                    }
                    Button { tabRouter.selected = .profile } label: {
                        avatar
                    }
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Brand.textTertiary).font(.system(size: 14))
                TextField("Search destinations…", text: $searchText)
                    .font(.montserrat(size: 13))
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
        }
    }

    @ViewBuilder private var greetingIcon: some View {
        if let url = Bundle.main.url(forResource: viewModel.timeOfDay.iconName, withExtension: "png"),
           let data = try? Data(contentsOf: url), let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 28, height: 28)
        }
    }

    @ViewBuilder private var avatar: some View {
        Group {
            if let data = viewModel.avatarImageData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                Text(viewModel.firstName.prefix(2).uppercased())
                    .font(.blauerNue(.heavy, size: 15))
                    .foregroundStyle(Brand.navy)
            }
        }
        .frame(width: 46, height: 46)
        .background(Color(hex: "b4dccd").opacity(0.88))
        .clipShape(Circle())
        .overlay(Circle().stroke(Brand.border, lineWidth: 1.5))
    }

    // MARK: Stats

    private var statsRow: some View {
        HStack(spacing: 0) {
            statCell(value: "\(viewModel.statTrips)", label: "TRIPS", color: Brand.navy)
            Divider()
            statCell(value: "\(viewModel.statPacked)", label: "ITEMS PACKED", color: Brand.green)
            Divider()
            statCell(value: "\(viewModel.statDestinations)", label: "DESTINATIONS", color: Brand.tealA)
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
    }

    private func statCell(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.blauerNue(.heavy, size: 22)).foregroundStyle(color)
            Text(label).font(.montserrat(.bold, size: 8)).tracking(1.2).foregroundStyle(Brand.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
    }

    // MARK: Bento

    private var bento: some View {
        VStack(spacing: 10) {
            NavigationLink {
                if let trip = viewModel.currentTrip?.trip {
                    PackingListView(trip: trip)
                } else {
                    NewTripView(onTripCreated: { Task { await viewModel.load() } })
                }
            } label: {
                HeroCardView(
                    trip: viewModel.currentTrip?.trip,
                    isPast: viewModel.currentTrip.map { viewModel.isPast($0.trip) } ?? false,
                    daysLabel: ""
                )
            }
            .buttonStyle(.plain)

            ProgressCardView(pct: viewModel.heroPct, packed: viewModel.heroPackedCount, total: viewModel.heroTotalSuggested)

            WeatherCardView(destination: viewModel.currentTrip?.trip.destination, weather: viewModel.weather)

            NavigationLink {
                if let trip = viewModel.currentTrip?.trip {
                    PackingListView(trip: trip)
                } else {
                    NewTripView(onTripCreated: { Task { await viewModel.load() } })
                }
            } label: {
                VideoCardView(videoURL: viewModel.videoURL, destination: viewModel.currentTrip?.trip.destination)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Others Also Packed

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Others Also Packed")
            let topPct = viewModel.popularItems.map(\.pct).max() ?? 0
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(viewModel.popularItems, id: \.name) { item in
                        PopularChipView(item: item, isTopPick: item.pct == topPct)
                    }
                }
            }
        }
    }

    // MARK: Explore Destinations

    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Explore Destinations")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.exploreDestinations) { dest in
                        ExploreCardView(destination: dest)
                    }
                }
            }
        }
    }

    // MARK: Your Trips

    private var tripsSection: some View {
        Group {
            if !viewModel.trips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("Your Trips")
                    LazyVGrid(columns: [GridItem(.flexible())], spacing: 14) {
                        ForEach(viewModel.sortedTrips) { owned in
                            NavigationLink {
                                PackingListView(trip: owned.trip)
                            } label: {
                                TripGridCardView(
                                    owned: owned,
                                    isActive: owned.id == viewModel.currentTrip?.id,
                                    isPast: viewModel.isPast(owned.trip),
                                    daysLabel: daysLabel(for: owned.trip)
                                )
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) {
                                    Task { await viewModel.deleteOrLeaveTrip(owned) }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func daysLabel(for trip: Trip) -> String {
        if viewModel.isPast(trip) { return "past trip" }
        guard let days = viewModel.daysAway(trip) else { return "" }
        if days > 0 { return "\(days) day\(days == 1 ? "" : "s") away" }
        if days == 0 { return "today!" }
        return "underway"
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.montserrat(.bold, size: 17)).foregroundStyle(Brand.textPrimary)
            Rectangle().fill(Brand.border).frame(height: 1)
        }
    }
}

#Preview {
    HomeView()
}
