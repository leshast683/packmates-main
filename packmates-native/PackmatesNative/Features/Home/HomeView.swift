import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = HomeViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.trips.isEmpty && !viewModel.isLoading {
                    emptyState
                } else {
                    tripList
                }
            }
            .navigationTitle("Your Trips")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        NewTripView(onTripCreated: {
                            Task { await viewModel.loadTrips() }
                        })
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Sign Out") {
                        Task { await appState.signOut() }
                    }
                }
            }
            .task {
                await viewModel.loadTrips()
            }
            .refreshable {
                await viewModel.loadTrips()
            }
            .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
                Button("OK") { viewModel.errorMessage = nil }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "suitcase")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No trips yet")
                .font(.title2.bold())
            Text("Create your first trip to get a packing list built for it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            NavigationLink("Create a Trip") {
                NewTripView(onTripCreated: {
                    Task { await viewModel.loadTrips() }
                })
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private var tripList: some View {
        List {
            ForEach(viewModel.trips) { owned in
                NavigationLink {
                    PackingListPlaceholderView(trip: owned.trip)
                } label: {
                    TripRow(owned: owned)
                }
                .swipeActions {
                    Button(role: .destructive) {
                        Task { await viewModel.deleteOrLeaveTrip(owned) }
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
    }
}

private struct TripRow: View {
    let owned: OwnedTrip

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(owned.trip.destination)
                .font(.headline)
            if let fromDate = owned.trip.fromDate, let toDate = owned.trip.toDate {
                Text("\(fromDate) – \(toDate)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("\(owned.trip.travelers) traveler\(owned.trip.travelers == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// Stands in for the real packing list screen, built in a later milestone.
private struct PackingListPlaceholderView: View {
    let trip: Trip

    var body: some View {
        Text("Packing list for \(trip.destination) lands in a later milestone")
            .multilineTextAlignment(.center)
            .padding()
            .navigationTitle(trip.destination)
    }
}

#Preview {
    HomeView()
}
