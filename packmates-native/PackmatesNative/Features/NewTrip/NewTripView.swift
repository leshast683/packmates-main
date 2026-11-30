import SwiftUI

struct NewTripView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = NewTripViewModel()
    let onTripCreated: () -> Void

    var body: some View {
        Form {
            Section("Trip") {
                TextField("Trip name (optional)", text: $viewModel.tripName)

                VStack(alignment: .leading, spacing: 4) {
                    TextField("Destination", text: $viewModel.destination)
                        .onChange(of: viewModel.destination) {
                            viewModel.destinationChanged()
                        }
                    ForEach(viewModel.suggestions) { suggestion in
                        Button {
                            viewModel.selectSuggestion(suggestion)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(suggestion.name)
                                if let admin1 = suggestion.admin1 ?? suggestion.country {
                                    Text(admin1).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                DatePicker("From", selection: $viewModel.fromDate, displayedComponents: .date)
                    .onChange(of: viewModel.fromDate) { viewModel.datesChanged() }
                DatePicker("To", selection: $viewModel.toDate, displayedComponents: .date)
                    .onChange(of: viewModel.toDate) { viewModel.datesChanged() }

                Stepper("Travelers: \(viewModel.travelers)", value: $viewModel.travelers, in: 1...20)

                if viewModel.isLoadingWeather {
                    ProgressView()
                } else if !viewModel.weatherTags.isEmpty {
                    HStack {
                        ForEach(viewModel.weatherTags, id: \.self) { tag in
                            Text(tag.capitalized)
                                .font(.caption.bold())
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                }
            }

            Section("Activities") {
                FlowChips(
                    categories: NewTripViewModel.activityChipCategories,
                    selected: viewModel.selectedActivities,
                    onToggle: viewModel.toggleActivity
                )
            }

            Section("More") {
                TextField("Notes", text: $viewModel.notes, axis: .vertical)
                TextField("Airline (optional)", text: $viewModel.airline)
            }

            if let message = viewModel.errorMessage {
                Section {
                    Text(message).foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task {
                        if await viewModel.save() {
                            onTripCreated()
                            dismiss()
                        }
                    }
                } label: {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Text("Save Trip")
                    }
                }
                .disabled(viewModel.isSaving || viewModel.destination.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .navigationTitle("New Trip")
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 90) }
    }
}

/// Simple wrapping chip layout for the 15 activity categories.
private struct FlowChips: View {
    let categories: [PackingCategory]
    let selected: Set<PackingCategory>
    let onToggle: (PackingCategory) -> Void

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(categories, id: \.self) { category in
                let isSelected = selected.contains(category)
                Button {
                    onToggle(category)
                } label: {
                    Text(category.rawValue)
                        .font(.caption)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(isSelected ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
                        .foregroundStyle(isSelected ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    NavigationStack { NewTripView(onTripCreated: {}) }
}
