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
                        VStack(alignment: .leading, spacing: 24) {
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

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Trending Destinations").font(.blauerNue(.heavy, size: 17)).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.destinations) { dest in
                        destCard(dest)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func destPhoto(_ filename: String) -> UIImage? {
        // Same bundle-flattening note as DiscoverContentLoader — no
        // subdirectory preserved at runtime.
        let name = (filename as NSString).lastPathComponent.replacingOccurrences(of: ".jpg", with: "")
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private func destCard(_ dest: DiscoverDestination) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let uiImage = destPhoto(dest.img) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                LinearGradient(colors: CSSGradientParser.hexColors(from: dest.fallback), startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .bottom, endPoint: .top)
            VStack(alignment: .leading, spacing: 2) {
                Text(dest.name).font(.montserrat(.bold, size: 14)).foregroundStyle(.white)
                Text(dest.country).font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.8))
            }
            .padding(8)
        }
        .frame(width: 140, height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var travelersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Community Travelers").font(.blauerNue(.heavy, size: 17)).padding(.horizontal)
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
        VStack(spacing: 6) {
            Text(traveler.avatar)
                .font(.headline)
                .frame(width: 56, height: 56)
                .background(LinearGradient(colors: CSSGradientParser.hexColors(from: traveler.color), startPoint: .topLeading, endPoint: .bottomTrailing))
                .foregroundStyle(.white)
                .clipShape(Circle())
            Text(traveler.name).font(.montserrat(.bold, size: 12)).lineLimit(1)
            Text(traveler.city).font(.montserrat(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            if traveler.isReal {
                Text("Verified").font(.montserrat(size: 10)).foregroundStyle(.blue)
            }
        }
        .frame(width: 100)
    }

    private var inspirationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Inspiration for you").font(.blauerNue(.heavy, size: 17)).padding(.horizontal)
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

#Preview {
    DiscoverView()
}
