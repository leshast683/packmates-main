import SwiftUI

/// Port of discover.html's Trip Itinerary Modal (openTripModal()) —
/// Itinerary/Packing List tabs over fully static demo data.
///
/// No "Before You Go" brief here: the AI insight for an inspiration trip
/// lives on its card in the Discover list (InspirationCardView), and showing
/// the full AI block again on the detail screen was redundant.
struct TripItineraryView: View {
    let trip: SharedTrip

    @State private var tab = Tab.itinerary
    @State private var language = LanguageManager.shared
    /// Supplied when this is shown as a floating card over Discover (the
    /// normal case); nil only if it is ever pushed instead.
    var onClose: (() -> Void)? = nil

    @State private var photoURL: String?
    @Environment(\.dismiss) private var dismiss
    private let pexels = PexelsService()

    enum Tab: CaseIterable {
        case itinerary, packing
        var labelKey: String {
            switch self {
            case .itinerary: "discover.itineraryTab"
            case .packing: "discover.packingListTab"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                banner
                detailCard
            }
        }
        .background(Brand.bg)
        .toolbar(.hidden, for: .navigationBar)
        // Same query InspirationCardView uses, so the cached photo is the one
        // the card showed — tapping through keeps the same image.
        .task { photoURL = await pexels.photoURL(for: trip.query) }
    }

    /// The photo is a .background of a fixed-size container, never a ZStack
    /// sibling: a .scaledToFill() AsyncImage reports its native pixel width
    /// as the stack's, which lays the whole screen out wider than the device.
    private var banner: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 210)
            .background {
                if let photoURL, let url = URL(string: photoURL) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { Brand.navyDeep }
                    }
                } else {
                    LinearGradient(colors: CSSGradientParser.hexColors(from: trip.fallback),
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipped()
            .overlay {
                LinearGradient(colors: [.black.opacity(0.1), Brand.navyDeep.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) { bannerTitle }
            // .overlay, not a ZStack child: anchored to this view's own
            // bounds so the card's rounded clipShape can't cut it off, the
            // same reason TravelerDetailView's close button is an overlay.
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
                .buttonStyle(.plain)
                .padding(14)
            }
    }

    /// Name, country and dates sit on the photo, the same way Home's hero
    /// card presents a trip: white, with a soft halo plus a tight shadow so
    /// they hold up over a bright image.
    private var bannerTitle: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(trip.dest)
                .font(.blauerNue(.heavy, size: 26))
                .foregroundStyle(.white)
            HStack(spacing: 5) {
                LocationPinIcon()
                    .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 13, height: 13)
                Text(trip.country).font(.montserrat(.medium, size: 14))
            }
            .foregroundStyle(.white)
            Text(trip.dates)
                .font(.montserrat(size: 12.5))
                .foregroundStyle(.white)
        }
        .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
        .shadow(color: .black.opacity(0.5), radius: 2)
        .padding(.horizontal, 20)
        .padding(.bottom, 44)
    }

    /// Port of tripPreview.html's mobile `.tripPreviewMain` — a white sheet
    /// with rounded top corners riding 26pt up over the banner, so the
    /// content reads as a card floating on the photo rather than a section
    /// butted against it.
    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text(language.tr($0.labelKey)).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            switch tab {
            case .itinerary: itineraryList
            case .packing: packingList
            }
        }
        .padding(.top, 26)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface)
        .clipShape(.rect(topLeadingRadius: 26, topTrailingRadius: 26))
        .shadow(color: .black.opacity(0.08), radius: 14, y: -4)
        // Negative padding, not .offset — offset would leave a 26pt gap at
        // the bottom of the scroll content.
        .padding(.top, -26)
    }

    private var itineraryList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(trip.itinerary) { day in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(day.emoji) \(day.day): \(day.title)").font(.subheadline.bold())
                    ForEach(day.acts, id: \.self) { act in
                        Text("• \(act)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    /// Port of discover.html's `.ti-pack-chips` — each item is its own chip
    /// with its artwork in front of the name, rather than one comma-joined
    /// paragraph per category, which gave the eye nothing to land on.
    private var packingList: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(trip.packing) { category in
                VStack(alignment: .leading, spacing: 8) {
                    Text(category.cat)
                        .font(.montserrat(.heavy, size: 10)).tracking(1.1)
                        .foregroundStyle(Brand.textTertiary)
                    FlowLayout(spacing: 6) {
                        ForEach(category.items, id: \.self) { itemChip($0) }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func itemChip(_ name: String) -> some View {
        HStack(spacing: 6) {
            if let asset = PackingIcons.assetNameForCustomItem(name), UIImage(named: asset) != nil {
                Image(asset).resizable().scaledToFit().frame(width: 22, height: 22)
            } else {
                Image(systemName: "bag.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Brand.tealA)
                    .frame(width: 22, height: 22)
            }
            Text(name).font(.montserrat(.semibold, size: 11.5)).foregroundStyle(Brand.textSecondary)
        }
        .padding(.leading, 4).padding(.trailing, 11).padding(.vertical, 4)
        .background(Brand.surface, in: Capsule())
        .overlay(Capsule().stroke(Brand.border, lineWidth: 1))
    }

}


/// Simple flex-wrap equivalent for the item chips — same approach as
/// TravelerDetailView's and PackingListView's own copies, kept private
/// per-file for the reason noted there.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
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
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
