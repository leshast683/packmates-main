import SwiftUI
import UIKit

struct DiscoverView: View {
    @State private var viewModel = DiscoverViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 28) {
                            trendingSection
                            travelersSection
                            inspirationSection
                        }
                        .padding(.vertical)
                    }
                    .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 90) }
                }
            }
            .navigationTitle("Discover")
            .task { await viewModel.load() }
        }
    }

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
        .padding(.horizontal)
    }

    // MARK: Trending Destinations

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "flame.fill", gradient: [Color(hex: "ff8c00"), Color(hex: "f75000")], title: "Trending Destinations")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.destinations) { dest in
                        DestinationCardView(destination: dest)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    // MARK: Community Travelers

    private var travelersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "person.2.fill", gradient: [Color(hex: "1a4f7a"), Color(hex: "113a58")], title: "Community Travelers")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.travelers) { traveler in
                        NavigationLink {
                            TravelerDetailView(traveler: traveler, viewModel: viewModel)
                        } label: {
                            travelerCard(traveler)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func travelerCard(_ traveler: CommunityTraveler) -> some View {
        VStack(spacing: 8) {
            Text(traveler.avatar)
                .font(.blauerNue(.heavy, size: 18))
                .frame(width: 52, height: 52)
                .background(LinearGradient(colors: CSSGradientParser.hexColors(from: traveler.color), startPoint: .topLeading, endPoint: .bottomTrailing))
                .foregroundStyle(.white)
                .clipShape(Circle())
            VStack(spacing: 2) {
                Text(traveler.name).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary).lineLimit(1)
                Text(traveler.city).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary).lineLimit(1)
            }
            if traveler.isReal {
                Text("Verified").font(.montserrat(.bold, size: 9)).foregroundStyle(Brand.green)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 18)
        .frame(width: 160)
        .background(Brand.surface)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: Inspiration

    private var inspirationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "sparkles", gradient: [Color(hex: "4a8c1c"), Color(hex: "2d6010")], title: "Inspiration for you")
            ForEach(viewModel.sharedTrips) { trip in
                NavigationLink {
                    TripItineraryView(trip: trip)
                } label: {
                    inspirationCard(trip)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func inspirationCard(_ trip: SharedTrip) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: CSSGradientParser.hexColors(from: trip.fallback), startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.dest).font(.montserrat(.bold, size: 14)).foregroundStyle(.white)
                Text(trip.dates).font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.85))
            }
            .padding(10)
        }
        .frame(height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }
}

/// Port of discover.html's `.dest-card` — bigger and richer than Home's
/// Explore Destinations card: a "trips" count pill, a heart/favorite
/// toggle, and a circular arrow button, on top of the same
/// gradient-scrim-over-photo treatment.
private struct DestinationCardView: View {
    let destination: DiscoverDestination
    @State private var isLiked = false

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

#Preview {
    DiscoverView()
}
