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
