import SwiftUI

/// Port of discover.html's Trip Itinerary Modal (openTripModal()) —
/// Itinerary/Packing List tabs over fully static demo data, plus the AI
/// "Before You Go" destination brief.
struct TripItineraryView: View {
    let trip: SharedTrip

    @State private var tab = Tab.itinerary
    @State private var brief: DestinationBrief?
    @State private var isLoadingBrief = true
    @State private var language = LanguageManager.shared
    private let briefService = DestinationBriefService()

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
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(trip.dest).font(.blauerNue(.heavy, size: 24))
                    Text(trip.country).font(.montserrat(size: 15)).foregroundStyle(.secondary)
                    Text(trip.dates).font(.montserrat(size: 12)).foregroundStyle(.secondary)
                }
                .padding(.horizontal)

                briefSection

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
            .padding(.vertical)
        }
        .task { await loadBrief() }
    }

    /* Port of tripPreview.html's .byg-card: a photo-backed card holding a
       two-column grid of frosted tiles, one per brief field. This used to be
       four lines of "emoji + label + paragraph", which carried the same text
       but read as debug output next to the web version. The artwork is the
       same four PNGs the site serves from img/, bundled as byg_* imagesets. */
    private var briefSection: some View {
        Group {
            if isLoadingBrief {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
            } else if let brief {
                VStack(alignment: .leading, spacing: 0) {
                    briefHeader
                    Divider().overlay(Color(hex: "f0f3f5"))
                    briefGrid(brief)
                    if !brief.packingTips.isEmpty { packingTips(brief.packingTips) }
                }
                .background {
                    // .background, never a ZStack sibling: an aspect-filled
                    // photo as a sibling sizes the stack to the image instead
                    // of the content, which is how the auth screens ended up
                    // pushing their own cards off-screen.
                    Color.white
                    Image("byg_bg").resizable().scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: "e8edf1"), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
                .padding(.horizontal)
            }
        }
    }

    private var briefHeader: some View {
        HStack(spacing: 8) {
            Text(language.tr("tripPreview.beforeYouGo").uppercased())
                .font(.montserrat(.bold, size: 11)).tracking(1.3)
                .foregroundStyle(Color(hex: "1a2a35"))
            Text("AI")
                .font(.montserrat(.bold, size: 10)).tracking(0.5)
                .foregroundStyle(Brand.tealA)
                .padding(.horizontal, 11).padding(.vertical, 3)
                .background(Color(hex: "e2f5ec"), in: Capsule())
                .overlay(Capsule().stroke(Color(hex: "b8e8d0"), lineWidth: 1.5))
            Spacer()
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
    }

    private func briefGrid(_ brief: DestinationBrief) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            briefTile("byg_visa", Color(hex: "7857d2"), language.tr("discover.brief.visa"), brief.visa)
            briefTile("byg_currency", Color(hex: "00a064"), language.tr("discover.brief.currency"), brief.currency)
            briefTile("byg_weather", Color(hex: "eaa014"), language.tr("discover.brief.weather"), brief.weather)
            briefTile("byg_safety", Color(hex: "e63c3c"), language.tr("discover.brief.safety"), brief.safety)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 16)
    }

    private func briefTile(_ asset: String, _ tint: Color, _ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The icon deliberately overflows its 58pt tinted square, exactly
            // as the web tile does — the box is the colour chip, not a frame.
            RoundedRectangle(cornerRadius: 14)
                .fill(tint.opacity(0.15))
                .frame(width: 58, height: 58)
                .overlay {
                    if let uiImage = Self.bundledIcon(asset) {
                        Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 74, height: 74)
                    }
                }
                .padding(.bottom, 10)

            Text(label.uppercased())
                .font(.montserrat(.bold, size: 11)).tracking(1.1)
                .foregroundStyle(Color(hex: "1a2a35"))
                .padding(.bottom, 7)

            Text(text)
                .font(.montserrat(size: 11))
                .foregroundStyle(Color(hex: "4b5a66"))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 160, alignment: .topLeading)
        .padding(14)
        // Plain translucent white, not .ultraThinMaterial — the material
        // renders near-opaque grey here and buried the map artwork the card
        // sits on, which is the whole point of the glass treatment.
        .background(.white.opacity(0.28), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.7), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.07), radius: 6, y: 2)
    }

    private func packingTips(_ tips: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Same key the web uses for this exact list (discover.html's
            // ti-weather-section), so the two don't drift apart in wording
            // or translation. A key that doesn't exist would render as the
            // raw key string — tr() falls back to it silently.
            Text(language.tr("discover.brief.weatherPicks").uppercased())
                .font(.montserrat(.bold, size: 11)).tracking(1.3)
                .foregroundStyle(Color(hex: "1a2a35"))
            ForEach(tips, id: \.self) { tip in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12)).foregroundStyle(Brand.tealA)
                        .padding(.top, 1)
                    Text(tip)
                        .font(.montserrat(size: 11))
                        .foregroundStyle(Color(hex: "4b5a66"))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.bottom, 16)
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

    /// The byg_* icons ship as loose bundle files under Resources/
    /// NewTripContent (TripOverviewView loads them the same way). Adding
    /// matching imagesets to Assets.xcassets would have bundled a second
    /// copy of each PNG for no gain.
    private static var iconCache: [String: UIImage] = [:]
    private static func bundledIcon(_ name: String) -> UIImage? {
        if let cached = iconCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        iconCache[name] = image
        return image
    }

    private func loadBrief() async {
        isLoadingBrief = true
        defer { isLoadingBrief = false }
        brief = await briefService.brief(destination: trip.dest, country: trip.country, dates: trip.dates)
    }
}
