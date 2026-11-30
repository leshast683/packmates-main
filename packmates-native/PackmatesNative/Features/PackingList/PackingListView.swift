import SwiftUI
import UIKit

struct PackingListView: View {
    @State private var viewModel: PackingListViewModel

    init(trip: Trip) {
        _viewModel = State(initialValue: PackingListViewModel(trip: trip))
    }

    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView()
            } else {
                list
            }
        }
        .navigationTitle(viewModel.trip.destination)
        .task { await viewModel.load() }
        .task {
            if let userId = try? await supabase.auth.session.user.id {
                LastTripStore.set(viewModel.trip.id, userId: userId)
            }
        }
        .onDisappear { viewModel.stopCollaboration() }
    }

    private var list: some View {
        List {
            if viewModel.totalCount > 0 {
                Section {
                    ProgressView(value: Double(viewModel.packedCount), total: Double(viewModel.totalCount))
                    Text("\(viewModel.packedCount) of \(viewModel.totalCount) packed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !viewModel.collab.othersPresent.isEmpty {
                Section {
                    Label(collabLabel, systemImage: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(viewModel.itemsByCategory, id: \.category) { group in
                Section(group.category.rawValue) {
                    ForEach(group.items) { item in
                        itemRow(item)
                    }
                }
            }

            Section("Add Item") {
                Picker("Category", selection: $viewModel.newCustomItemCategory) {
                    ForEach(PackingCategory.allCases, id: \.self) { category in
                        Text(category.rawValue).tag(category)
                    }
                }
                HStack {
                    TextField("Item name", text: $viewModel.newCustomItemName)
                    Button("Add") { viewModel.addCustomItem() }
                        .disabled(viewModel.newCustomItemName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var collabLabel: String {
        let others = viewModel.collab.othersPresent
        if others.count == 1 {
            return "\(others[0].name) is also packing"
        }
        return "\(others.count) others are also packing"
    }

    private func itemRow(_ item: PackingListViewModel.DisplayItem) -> some View {
        HStack {
            Button {
                viewModel.togglePacked(item)
            } label: {
                Image(systemName: item.packed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.packed ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)

            iconView(for: item)
                .frame(width: 28, height: 28)

            Text(item.name)
                .strikethrough(item.packed)
                .foregroundStyle(item.packed ? .secondary : .primary)

            Spacer()

            Stepper("\(item.qty)", onIncrement: { viewModel.incrementQty(item) }, onDecrement: { viewModel.decrementQty(item) })
                .labelsHidden()
                .fixedSize()
            Text("\(item.qty)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .swipeActions {
            Button(role: .destructive) {
                viewModel.dismiss(item)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func iconView(for item: PackingListViewModel.DisplayItem) -> some View {
        let assetName = item.isCustom
            ? PackingIcons.assetNameForCustomItem(item.name)
            : PackingIcons.assetName(category: item.category, name: item.name, gender: viewModel.userGender)
        if let assetName, let uiImage = UIImage(named: assetName) {
            Image(uiImage: uiImage).resizable().scaledToFit()
        } else {
            Image(systemName: "bag.fill").foregroundStyle(.secondary)
        }
    }
}
