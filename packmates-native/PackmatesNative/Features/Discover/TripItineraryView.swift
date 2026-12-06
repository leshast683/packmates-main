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
            .padding(.bottom, 88)
        }
        .background(Brand.bg)
        .ignoresSafeArea(edges: .top)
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
            .frame(height: 260)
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
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.black.opacity(0.3), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 16).padding(.top, 60)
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

    private var packingList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(trip.packing) { category in
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.cat).font(.subheadline.bold())
                    Text(category.items.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
            }
        }
    }

}
