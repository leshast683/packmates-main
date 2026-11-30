import SwiftUI

/// Port of discover.html's Traveler Profile Modal (openTravelerModal()).
struct TravelerDetailView: View {
    let traveler: CommunityTraveler
    @Bindable var viewModel: DiscoverViewModel

    @State private var coverPhotoURL: String?
    private let pexels = PexelsService()

    /// Real users: first name + last initial only ("Simon G."), never
    /// their full real last name, even in the expanded profile view.
    private var displayName: String {
        guard traveler.isReal else { return traveler.name }
        let parts = traveler.name.split(separator: " ")
        guard parts.count > 1, let lastInitial = parts[1].first else { return parts.first.map(String.init) ?? traveler.name }
        return "\(parts[0]) \(lastInitial)."
    }

    private var itemsPackedDisplay: String {
        let total = traveler.isReal ? traveler.itemsPacked : traveler.packingLists.reduce(0) { $0 + $1.items }
        return total >= 1000 ? String(format: "%.1fk", Double(total) / 1000) : "\(total)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                HStack(spacing: 10) {
                    Text(traveler.avatar)
                        .font(.title2.bold())
                        .frame(width: 60, height: 60)
                        .background(gradient(traveler.color))
                        .foregroundStyle(.white)
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName).font(.montserrat(.bold, size: 17))
                        Text(traveler.city).font(.montserrat(size: 12)).foregroundStyle(.secondary)
                        if !traveler.memberSince.isEmpty {
                            Text("Joined \(traveler.memberSince)").font(.montserrat(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if traveler.isReal {
                        Label("Verified Member", systemImage: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                    }
                }
                .padding(.horizontal)

                if !traveler.bio.isEmpty {
                    Text(traveler.bio).font(.subheadline).padding(.horizontal)
                }

                HStack {
                    stat("Trips", "\(traveler.trips)")
                    stat("Countries", "\(traveler.countries)")
                    stat("Items Packed", itemsPackedDisplay)
                }
                .padding(.horizontal)

                if !traveler.travelStyles.isEmpty {
                    chipSection("Travel Style", traveler.travelStyles)
                }
                if !traveler.places.isEmpty {
                    chipSection("Favorite Destinations", traveler.places)
                }
                if !traveler.activities.isEmpty {
                    chipSection("Activities", traveler.activities)
                }

                // Real members' packing history was never fetched from
                // anywhere, so this section is hidden outright for them
                // rather than shown empty — matches the web app exactly.
                if !traveler.isReal, !traveler.packingLists.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recent Packing Lists").font(.montserrat(.bold, size: 17)).padding(.horizontal)
                        ForEach(traveler.packingLists) { list in
                            HStack {
                                Text(list.name).font(.montserrat(size: 14))
                                Spacer()
                                Text("\(list.items) items").font(.montserrat(size: 13)).foregroundStyle(.secondary)
                                Text(list.status).font(.montserrat(size: 11)).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                Button {
                    viewModel.toggleFollow(traveler)
                } label: {
                    Text(viewModel.isFollowing(traveler) ? "Following" : "Follow")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(viewModel.isFollowing(traveler) ? .gray : .accentColor)
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .task { coverPhotoURL = await pexels.photoURL(for: traveler.coverDest) }
    }

    private var header: some View {
        ZStack {
            if let coverPhotoURL, let url = URL(string: coverPhotoURL) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    gradient(traveler.color)
                }
            } else {
                gradient(traveler.color)
            }
        }
        .frame(height: 140)
        .clipped()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack {
            Text(value).font(.blauerNue(.heavy, size: 20))
            Text(label).font(.montserrat(.bold, size: 9)).tracking(1).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func chipSection(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.montserrat(.bold, size: 15)).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(items, id: \.self) { item in
                        Text(item)
                            .font(.montserrat(size: 12))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.quaternary, in: Capsule())
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func gradient(_ cssLinearGradient: String) -> some View {
        // Demo data stores CSS gradient strings; parsed for the two hex
        // colors and rendered as a SwiftUI LinearGradient equivalent.
        let hexColors = CSSGradientParser.hexColors(from: cssLinearGradient)
        return LinearGradient(
            colors: hexColors.isEmpty ? [.gray] : hexColors,
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

enum CSSGradientParser {
    static func hexColors(from css: String) -> [Color] {
        let pattern = #"#([0-9a-fA-F]{6})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let matches = regex.matches(in: css, range: NSRange(css.startIndex..., in: css))
        return matches.compactMap { match -> Color? in
            guard let range = Range(match.range(at: 1), in: css) else { return nil }
            return Color(hex: String(css[range]))
        }
    }
}

extension Color {
    init(hex: String) {
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
