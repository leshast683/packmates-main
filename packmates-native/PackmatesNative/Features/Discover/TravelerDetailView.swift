import SwiftUI

/// Port of discover.html's Traveler Profile Modal (openTravelerModal()),
/// styled from style.css's `.tp-*` rules (shared across pages, not
/// discover.html's own inline <style>).
struct TravelerDetailView: View {
    let traveler: CommunityTraveler
    @Bindable var viewModel: DiscoverViewModel
    /// Optional: set when presented via DiscoverView's custom card overlay
    /// (so the tab bar stays visible around it) instead of a real push/
    /// sheet — falls back to the environment's dismiss otherwise.
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var language = LanguageManager.shared

    /// Real users: first name + last initial only ("Simon G."), never
    /// their full real last name, even in the expanded profile view.
    private var displayName: String {
        guard traveler.isReal else { return traveler.name }
        return traveler.name.firstNameWithLastInitial
    }

    private var itemsPackedDisplay: String {
        let total = traveler.isReal ? traveler.itemsPacked : traveler.packingLists.reduce(0) { $0 + $1.items }
        return total >= 1000 ? String(format: "%.1fk", Double(total) / 1000) : "\(total)"
    }

    private var bioText: String {
        if !traveler.bio.isEmpty { return traveler.bio }
        return traveler.isReal ? language.tr("discover.noBioYet") : ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                avatarRow

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text(displayName).font(.montserrat(.bold, size: 19)).foregroundStyle(Brand.textPrimary)
                        if traveler.isReal {
                            Text(language.tr("discover.verifiedRealMember")).font(.montserrat(.bold, size: 11)).foregroundStyle(Brand.green)
                        }
                    }

                    HStack(spacing: 5) {
                        // The one pin shape used across the app (profile,
                        // hero and weather cards), in the signature green —
                        // this was an SF Symbol in a red found nowhere else.
                        LocationPinIcon()
                            .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .foregroundStyle(Brand.green)
                            .frame(width: 12, height: 12)
                        Text(traveler.city).font(.montserrat(size: 12)).foregroundStyle(Brand.textTertiary)
                    }

                    if !traveler.memberSince.isEmpty || !traveler.gender.isEmpty || !traveler.level.isEmpty {
                        HStack(spacing: 14) {
                            if !traveler.memberSince.isEmpty {
                                Text(language.tr("discover.joinedOn", ["date": traveler.memberSince]))
                            }
                            if !traveler.gender.isEmpty {
                                Text(language.tr("discover.genderPrefix", ["gender": traveler.gender.capitalized]))
                            }
                            if !traveler.level.isEmpty {
                                Text(traveler.level)
                            }
                        }
                        .font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                    }

                    if !bioText.isEmpty {
                        Text(bioText).font(.montserrat(size: 13)).foregroundStyle(Brand.textSecondary)
                    }

                    statsRow
                        .padding(.vertical, 4)

                    if !traveler.travelStyles.isEmpty {
                        chipSection(language.tr("discover.travelStyle").uppercased(), traveler.travelStyles, style: .plain)
                    }
                    if !traveler.places.isEmpty {
                        destinationSection(traveler.places)
                    }
                    if !traveler.activities.isEmpty {
                        chipSection(language.tr("discover.favoriteActivities").uppercased(), traveler.activities, style: .activity)
                    }

                    // Real members' packing history was never fetched from
                    // anywhere, so this section is hidden outright for them
                    // rather than shown empty — matches the web app exactly.
                    if !traveler.isReal, !traveler.packingLists.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(language.tr("discover.recentPackingLists").uppercased())
                                .font(.montserrat(.bold, size: 10)).tracking(0.8).foregroundStyle(Brand.textTertiary)
                            ForEach(traveler.packingLists) { list in
                                HStack {
                                    Text(list.name).font(.montserrat(size: 14))
                                    Spacer()
                                    Text(language.tr("discover.itemsBadge", ["count": "\(list.items)"])).font(.montserrat(size: 13)).foregroundStyle(.secondary)
                                    Text(list.status).font(.montserrat(size: 11)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
    }

    private var header: some View {
        ZStack {
            // Preset bundled photo, chosen by the same stable key and the
            // same hash the website uses (TravelerCovers / lib/traveler-
            // covers.js), so a traveler's banner is identical in both. This
            // was an AsyncImage over a per-traveler Pexels fetch: a network
            // round-trip every time a profile was opened, showing the flat
            // gradient until it answered and forever if it didn't.
            if let cover = TravelerCovers.image(for: traveler.followKey) {
                Image(uiImage: cover).resizable().scaledToFill()
            } else {
                gradient(traveler.color)
            }
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom)
        }
        .frame(height: 190)
        .frame(maxWidth: .infinity)
        .clipped()
        // An overlay, not a ZStack child — a button placed as a ZStack
        // child here rendered clipped off (overflowing past the header's
        // own top/trailing edge), cut off by the card's rounded-corner
        // clipShape in DiscoverView. .overlay keeps it reliably anchored
        // to this view's own bounds instead.
        .overlay(alignment: .topTrailing) {
            Button {
                if let onClose { onClose() } else { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .padding(14)
        }
    }

    private var avatarRow: some View {
        HStack(alignment: .bottom) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "7cc63e"), Brand.tealA], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 112, height: 112)
                    .overlay {
                        Text(traveler.avatar)
                            .font(.blauerNue(.heavy, size: 28))
                            .foregroundStyle(.white)
                            .frame(width: 104, height: 104)
                            .background(gradient(traveler.color))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Brand.surface, lineWidth: 3))
                    }
                Circle()
                    .fill(Color(hex: "7cc63e"))
                    .frame(width: 18, height: 18)
                    .overlay(Circle().stroke(Brand.surface, lineWidth: 3))
                    .offset(x: -2, y: -2)
            }
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)

            Spacer()

            Button {
                viewModel.toggleFollow(traveler)
            } label: {
                HStack(spacing: 5) {
                    if !viewModel.isFollowing(traveler) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                    }
                    Text(viewModel.isFollowing(traveler) ? language.tr("discover.packmateFollowing") : language.tr("discover.packmateFollow"))
                        .font(.montserrat(.bold, size: 13))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(
                    LinearGradient(colors: [Color(hex: "7cc63e"), Brand.greenDark], startPoint: .leading, endPoint: .trailing),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .padding(.bottom, 6)
        }
        .padding(.horizontal, 22)
        .offset(y: -56)
        .padding(.bottom, -56)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(icon: "globe", label: language.tr("discover.stats.trips").uppercased(), value: "\(traveler.trips)")
            Divider().frame(height: 36)
            stat(icon: "mappin.circle", label: language.tr("discover.stats.countries").uppercased(), value: "\(traveler.countries)")
            Divider().frame(height: 36)
            stat(icon: "checklist", label: language.tr("discover.stats.itemsPacked").uppercased(), value: itemsPackedDisplay)
        }
        .padding(.vertical, 10)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
    }

    private func stat(icon: String, label: String, value: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(Brand.tealA)
                .frame(width: 26, height: 26)
                .background(Brand.tealA.opacity(0.1), in: Circle())
            Text(value).font(.montserrat(.bold, size: 16)).foregroundStyle(Brand.textPrimary)
            Text(label).font(.montserrat(.bold, size: 8)).tracking(0.8).foregroundStyle(Brand.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private enum ChipStyle { case plain, place, activity }

    /// Favourite destinations, one card per place.
    ///
    /// These were plain text chips, so five countries were five words and
    /// the only photograph anywhere on the card was the traveller's own
    /// banner. Each place carries its own picture now — the whole point of
    /// a destination is what it looks like.
    private func destinationSection(_ places: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("discover.favoriteDestinations").uppercased())
                .font(.montserrat(.bold, size: 10)).tracking(0.8).foregroundStyle(Brand.textTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(places, id: \.self) { place in
                        DestinationChipCard(name: place)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func chipSection(_ title: String, _ items: [String], style: ChipStyle) -> some View {
        // Port of discover.html's activityIcon(a) prefix on each Favorite
        // Activities chip - travel-style/place chips stay plain text,
        // matching the web modal exactly.
        let displayItems = style == .activity ? items.map { "\(ActivityIcons.icon(for: $0)) \($0)" } : items
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.montserrat(.bold, size: 10)).tracking(0.8).foregroundStyle(Brand.textTertiary)
            FlowChipsLayout(items: displayItems) { item in
                chip(item, style: style)
            }
        }
    }

    private func chip(_ text: String, style: ChipStyle) -> some View {
        let (fg, bg, border): (Color, Color, Color) = switch style {
        case .plain: (Brand.textSecondary, Brand.bg, Brand.border)
        case .place: (Brand.navy, Brand.navy.opacity(0.06), Brand.navy.opacity(0.15))
        case .activity: (Color(hex: "5a8e2a"), Color(hex: "7cc63e").opacity(0.1), Color(hex: "7cc63e").opacity(0.3))
        }
        return Text(text)
            .font(.montserrat(.medium, size: 12))
            .foregroundStyle(fg)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(bg, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1.5))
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

/// Simple wrapping chip layout (SwiftUI's `Layout` protocol) — the real
/// page wraps chips onto multiple lines rather than a single horizontal
/// scroll strip.
private struct FlowChipsLayout<Content: View>: View {
    let items: [String]
    @ViewBuilder let content: (String) -> Content

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { content($0) }
        }
    }
}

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
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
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

/// One favourite destination: its photo, its name.
///
/// The photo comes from the same proxied Pexels endpoint the trip cards
/// use, which caches per query on the device — so a profile opened twice
/// costs one request, and the generic traveller cover art stands in while
/// it loads or if it never arrives. Keyed on the destination name, so two
/// different countries can never land on the same picture.
private struct DestinationChipCard: View {
    let name: String

    @State private var photoURL: String?
    private let pexels = PexelsService()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(width: 128, height: 82)
                .background {
                    if let photoURL, let url = URL(string: photoURL) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() } else { placeholder }
                        }
                    } else {
                        placeholder
                    }
                }
                .clipped()

            Text(name)
                .font(.montserrat(.semibold, size: 11.5))
                .foregroundStyle(Brand.textPrimary)
                .lineLimit(1)
                .frame(width: 128, alignment: .leading)
                .padding(.horizontal, 9).padding(.vertical, 7)
        }
        .frame(width: 128)
        .background(Brand.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
        .task {
            guard photoURL == nil else { return }
            photoURL = await pexels.photoURL(for: "\(name) travel destination")
        }
    }

    /// Bundled, so a destination always has a picture even offline.
    @ViewBuilder private var placeholder: some View {
        if let uiImage = TravelerCovers.image(for: name) {
            Image(uiImage: uiImage).resizable().scaledToFill()
        } else {
            Brand.border
        }
    }
}
