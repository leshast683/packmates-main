import SwiftUI
import UIKit

struct DiscoverView: View {
    @State private var viewModel = DiscoverViewModel()
    @State private var selectedTraveler: CommunityTraveler?
    @State private var selectedTrip: SharedTrip?
    @State private var language = LanguageManager.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Group {
                    if viewModel.isLoading {
                        ProgressView()
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 28) {
                                heroBanner
                                trendingSection
                                travelersSection
                                PartnerAppCard()
                                inspirationSection
                            }
                            .padding(.bottom)
                        }
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 90) }
                        .ignoresSafeArea(edges: .top)
                    }
                }
                /* Every other tab paints this behind its content and this
                   one did not, which was invisible until the phone was in
                   dark mode: a NavigationStack with no background of its
                   own falls through to the system's, near-white in light
                   mode and black in dark. The palette has no dark
                   variants — Brand.bg is a fixed #eef1f5 and the section
                   headings a fixed navy — so on black the headings were
                   navy on black and close to unreadable. */
                .background(Brand.bg)

                // A system `.sheet` covers the whole window, including the
                // custom tab bar (which lives in a sibling layer at the
                // RootView level, outside this screen's own hierarchy) — a
                // same-layer overlay instead keeps the tab bar visible
                // around/behind the card, like the real app's floating
                // modal, rather than hiding it under a full-screen cover.
                if let selectedTrip {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture { self.selectedTrip = nil }

                    TripItineraryView(trip: selectedTrip) { self.selectedTrip = nil }
                        .background(Brand.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                        .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
                        .padding(.horizontal, 36)
                        .padding(.top, 50)
                        .padding(.bottom, 100)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let selectedTraveler {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture { self.selectedTraveler = nil }

                    NavigationStack {
                        TravelerDetailView(traveler: selectedTraveler, viewModel: viewModel) {
                            self.selectedTraveler = nil
                        }
                        .toolbar(.hidden, for: .navigationBar)
                    }
                    .background(Brand.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
                    // 36 here renders as the intended ~12pt gap from the
                    // true screen edge — see the side-margin fix elsewhere
                    // on this screen; horizontal padding on this view
                    // consistently loses its first ~24pt before anything
                    // becomes visible on screen.
                    .padding(.horizontal, 36)
                    .padding(.top, 50)
                    .padding(.bottom, 100)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: selectedTraveler?.id)
            .animation(.spring(duration: 0.3), value: selectedTrip?.id)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                await viewModel.load()
            }
        }
    }

    // MARK: Hero banner

    /// Port of discover.html's `.discover-hero` — a single wide photo
    /// with "Discover ✦ your next adventure" already baked into the
    /// image itself, so no separate text overlay is needed.
    private var heroBanner: some View {
        Group {
            if let uiImage = Self.heroImage {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                Brand.navyDeep
            }
        }
        .frame(height: 180)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private static let heroImage: UIImage? = {
        guard let url = Bundle.main.url(forResource: "discover-hero", withExtension: "jpg"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }()

    // MARK: Section headers

    /// Port of discover.html's `.section-head-new` — a small gradient
    /// icon circle + h2 title, one distinct gradient/icon per section.
    private func sectionHeader(icon: String, gradient: [Color], title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(
                    LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 8)
                )
            Text(title).font(.blauerNue(.heavy, size: 17)).foregroundStyle(Brand.textPrimary)
        }
        .padding(.horizontal, 40)
    }

    // MARK: Trending Destinations

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "flame.fill", gradient: [Color(hex: "ff8c00"), Color(hex: "f75000")], title: language.tr("discover.trendingDestinations"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.destinations) { dest in
                        DestinationCardView(destination: dest)
                    }
                }
                .padding(.horizontal, 40)
            }
        }
    }

    // MARK: Community Travelers

    private var travelersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "person.2.fill", gradient: [Color(hex: "1a4f7a"), Color(hex: "113a58")], title: language.tr("discover.communityTravelers"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.travelers) { traveler in
                        TravelerCardView(traveler: traveler, viewModel: viewModel, selectedTraveler: $selectedTraveler)
                    }
                }
                .padding(.horizontal, 40)
            }
        }
    }

    // MARK: Inspiration

    private var inspirationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "sparkles", gradient: [Color(hex: "4a8c1c"), Color(hex: "2d6010")], title: language.tr("discover.inspirationForYou"))
            VStack(spacing: 14) {
                ForEach(viewModel.sharedTrips) { trip in
                    Button { selectedTrip = trip } label: {
                        InspirationCardView(trip: trip)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 40)
        }
    }
}

/// Port of discover.html's `.dest-card` — bigger and richer than Home's
/// Explore Destinations card: a "trips" count pill, a heart/favorite
/// toggle, and a circular arrow button, on top of the same
/// gradient-scrim-over-photo treatment.
private struct DestinationCardView: View {
    let destination: DiscoverDestination
    @State private var isLiked = false
    @State private var language = LanguageManager.shared

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let uiImage = Self.bundledPhoto(destination.img) {
                    Image(uiImage: uiImage).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: CSSGradientParser.hexColors(from: destination.fallback), startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: 170, height: 240)

            LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.1), .clear], startPoint: .bottom, endPoint: .top)

            HStack {
                Text(destination.trips)
                    .font(.montserrat(.bold, size: 10))
                    .tracking(0.5)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.colorScheme, .dark)
                Spacer()
                Button {
                    isLiked.toggle()
                } label: {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isLiked ? Color(hex: "ff6060") : .white)
                        .frame(width: 30, height: 30)
                        .background(.ultraThinMaterial, in: Circle())
                        .environment(\.colorScheme, .dark)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.name)
                        .font(.montserrat(.bold, size: 16))
                        .foregroundStyle(.white)
                    Text(destination.country.uppercased())
                        .font(.montserrat(.bold, size: 9))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Brand.textPrimary)
                    .frame(width: 30, height: 30)
                    .background(.white, in: Circle())
            }
            .padding(14)
        }
        .frame(width: 170, height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
    }

    private static func bundledPhoto(_ filename: String) -> UIImage? {
        let name = (filename as NSString).lastPathComponent.replacingOccurrences(of: ".jpg", with: "")
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

/// Port of discover.html's `.traveler-card` — tapping the avatar/name/
/// city area opens the full profile (as a sheet, matching the real
/// app's floating modal rather than a push); the Trips/Countries stats
/// and the follow button live directly on the card too, per the real
/// markup (`renderTravelerCard`), not just in the detail modal.
private struct TravelerCardView: View {
    let traveler: CommunityTraveler
    @Bindable var viewModel: DiscoverViewModel
    @Binding var selectedTraveler: CommunityTraveler?
    @State private var language = LanguageManager.shared

    /// Port of renderTravelerCard's `${name.split(' ')[0]} ${(name.split(' ')[1]||'').charAt(0)}.`
    private var displayName: String {
        traveler.name.firstNameWithLastInitial
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                selectedTraveler = traveler
            } label: {
                VStack(spacing: 2) {
                    Text(traveler.avatar)
                        .font(.blauerNue(.heavy, size: 18))
                        .frame(width: 52, height: 52)
                        .background(LinearGradient(colors: CSSGradientParser.hexColors(from: traveler.color), startPoint: .topLeading, endPoint: .bottomTrailing))
                        .foregroundStyle(.white)
                        .clipShape(Circle())
                        .padding(.bottom, 6)
                    Text(displayName).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary).lineLimit(1)
                    Text(traveler.city).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .padding(.bottom, 10)

            HStack(spacing: 14) {
                cardStat(value: "\(traveler.trips)", label: language.tr("discover.stats.trips").uppercased())
                cardStat(value: "\(traveler.countries)", label: language.tr("discover.stats.countries").uppercased())
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .top) { Rectangle().fill(Brand.border).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Brand.border).frame(height: 1) }
            .padding(.bottom, 10)

            Button {
                viewModel.toggleFollow(traveler)
            } label: {
                Text(viewModel.isFollowing(traveler) ? language.tr("discover.packmateFollowing") : language.tr("discover.packmateFollow"))
                    .font(.montserrat(.bold, size: 11))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.plain)
            .foregroundStyle(viewModel.isFollowing(traveler) ? .white : Brand.green)
            .background(viewModel.isFollowing(traveler) ? Brand.green : Brand.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 14)
        .frame(width: 160)
        .background(Brand.surface)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func cardStat(value: String, label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.montserrat(.bold, size: 14)).foregroundStyle(Brand.textPrimary)
            Text(label).font(.montserrat(.bold, size: 8)).tracking(0.8).foregroundStyle(Brand.textTertiary)
        }
    }
}

/// Port of discover.html's `.inspo-card` — a real Pexels photo (fetched
/// by `trip.query`, matching `fetchDestPhoto` there), a "PUBLIC" badge,
/// a bookmark button, the travelers' avatar stack, and the destination
/// name over the image; country/dates sit in a plain body below.
private struct InspirationCardView: View {
    let trip: SharedTrip
    @State private var photoURL: String?
    @State private var isBookmarked = false
    @State private var brief: DestinationBrief?
    @State private var language = LanguageManager.shared
    private let pexels = PexelsService()
    private let briefService = DestinationBriefService()

    /// One line of the AI brief, short enough to sit on a card. The packing
    /// tip is the useful one here — it's the only field that says something
    /// you'd act on before opening the trip — with the forecast as a
    /// fallback for a brief that came back without tips.
    private var aiLine: String? {
        if let tip = brief?.packingTips.first(where: { !$0.isEmpty }) { return tip }
        guard let weather = brief?.weather, !weather.isEmpty else { return nil }
        return weather
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let photoURL, let url = URL(string: photoURL) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() } else { fallback }
                        }
                    } else {
                        fallback
                    }
                }
                .frame(height: 130)
                .frame(maxWidth: .infinity)

                LinearGradient(colors: [.black.opacity(0.65), .black.opacity(0.1), .clear], startPoint: .bottom, endPoint: .top)

                HStack {
                    Text(language.tr("discover.public").uppercased())
                        .font(.montserrat(.bold, size: 9))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Color(hex: "7cc63e").opacity(0.85), in: Capsule())
                    Spacer()
                    Button {
                        isBookmarked.toggle()
                    } label: {
                        Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                            .environment(\.colorScheme, .dark)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                HStack(alignment: .bottom) {
                    HStack(spacing: -6) {
                        ForEach(Array(trip.avatars.enumerated()), id: \.offset) { _, avatar in
                            Text(avatar.i)
                                .font(.montserrat(.bold, size: 8))
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(Color(hex: avatar.c.trimmingCharacters(in: CharacterSet(charactersIn: "#"))), in: Circle())
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                        if trip.extra > 0 {
                            Text("+\(trip.extra)")
                                .font(.montserrat(.bold, size: 8))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(.black.opacity(0.45), in: Capsule())
                                .overlay(Capsule().stroke(.white, lineWidth: 2))
                        }
                    }
                    Spacer()
                    Text(trip.dest)
                        .font(.blauerNue(.heavy, size: 16))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.7), radius: 4, y: 1)
                        .multilineTextAlignment(.trailing)
                }
                .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text(trip.country.uppercased()).font(.montserrat(.bold, size: 11)).foregroundStyle(Brand.green)
                    Text("•").foregroundStyle(Brand.textTertiary)
                    Text(trip.dates).font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
                }

                if let aiLine {
                    HStack(alignment: .top, spacing: 7) {
                        Text("AI")
                            .font(.montserrat(.bold, size: 9)).tracking(0.5)
                            .foregroundStyle(Brand.tealA)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color(hex: "e2f5ec"), in: Capsule())
                            .overlay(Capsule().stroke(Color(hex: "b8e8d0"), lineWidth: 1))
                        Text(aiLine)
                            .font(.montserrat(size: 11))
                            .foregroundStyle(Brand.textSecondary)
                            .lineSpacing(2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .background(Brand.surface)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .task {
            // Both run concurrently, and the brief is cached per destination
            // under the same key TripItineraryView reads, so opening the trip
            // from here costs nothing extra. A failed fetch falls back to the
            // bundled brief, and a card with neither simply omits the line.
            async let photo = pexels.photoURL(for: trip.query)
            async let fetched = briefService.brief(destination: trip.dest, country: trip.country, dates: trip.dates)
            photoURL = await photo
            brief = await fetched
        }
    }

    private var fallback: some View {
        LinearGradient(colors: CSSGradientParser.hexColors(from: trip.fallback), startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

#Preview {
    DiscoverView()
}
