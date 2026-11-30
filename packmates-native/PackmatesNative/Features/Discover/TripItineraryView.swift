import SwiftUI

/// Port of discover.html's Trip Itinerary Modal (openTripModal()) —
/// Itinerary/Packing List tabs over fully static demo data, plus the AI
/// "Before You Go" destination brief.
struct TripItineraryView: View {
    let trip: SharedTrip

    @State private var tab = Tab.itinerary
    @State private var brief: DestinationBrief?
    @State private var isLoadingBrief = true
    private let briefService = DestinationBriefService()

    enum Tab: String, CaseIterable { case itinerary = "Itinerary", packing = "Packing List" }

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
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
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

    private var briefSection: some View {
        Group {
            if isLoadingBrief {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if let brief {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Before You Go").font(.montserrat(.bold, size: 17))
                    briefTile("🛂", "Visa", brief.visa)
                    briefTile("💳", "Currency", brief.currency)
                    briefTile("🌤️", "Weather", brief.weather)
                    briefTile("🛡️", "Safety", brief.safety)
                    if !brief.packingTips.isEmpty {
                        Text("Packing Tips").font(.subheadline.bold())
                        ForEach(brief.packingTips, id: \.self) { tip in
                            Label(tip, systemImage: "checkmark.circle")
                                .font(.caption)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func briefTile(_ icon: String, _ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(icon) \(label)").font(.caption.bold())
            Text(text).font(.caption).foregroundStyle(.secondary)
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

    private func loadBrief() async {
        isLoadingBrief = true
        defer { isLoadingBrief = false }
        brief = await briefService.brief(destination: trip.dest, country: trip.country, dates: trip.dates)
    }
}
