import SwiftUI

struct NotificationsView: View {
    @State private var viewModel = NotificationsViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView()
                } else if viewModel.notifications.isEmpty {
                    ContentUnavailableView("No notifications yet", systemImage: "bell")
                } else {
                    list
                }
            }
            .navigationTitle("Notifications")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Mark All Read") { Task { await viewModel.markAllRead() } }
                        Button("Clear All", role: .destructive) { Task { await viewModel.clearAll() } }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .task { await viewModel.runChecksAndLoad() }
            .onDisappear { viewModel.stop() }
        }
    }

    private var list: some View {
        let groups = Self.grouped(viewModel.notifications)
        return List {
            ForEach(groups, id: \.label) { group in
                Section(group.label) {
                    ForEach(group.items) { entry in
                        row(entry)
                    }
                }
            }
        }
    }

    private func row(_ entry: NotificationEntry) -> some View {
        Button {
            Task { await viewModel.markRead(entry) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: Self.icon(for: entry.type))
                    .foregroundStyle(Self.color(for: entry.type))
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(entry.text))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fontWeight(entry.read ? .regular : .semibold)
                    Text(Self.relativeTime(from: entry.time))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private static func icon(for type: NotificationType) -> String {
        switch type {
        case .packing: "checklist"
        case .reminder: "clock"
        case .alert: "exclamationmark.triangle"
        case .trip: "airplane"
        case .join: "person.2"
        case .social: "bubble.left"
        case .achievement: "star"
        case .weather: "cloud.sun"
        }
    }

    private static func color(for type: NotificationType) -> Color {
        switch type {
        case .packing: .green
        case .reminder, .weather: .blue
        case .alert: .orange
        case .trip: .green
        case .join, .social: .purple
        case .achievement: .yellow
        }
    }

    private static func relativeTime(from date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if seconds < 86400 {
            let hours = Int(seconds / 3600)
            return hours == 1 ? "1 hour ago" : "\(hours) hours ago"
        }
        if seconds < 7 * 86400 {
            let days = Int(seconds / 86400)
            return days == 1 ? "1 day ago" : "\(days) days ago"
        }
        let weeks = Int(seconds / (7 * 86400))
        return weeks == 1 ? "1 week ago" : "\(weeks) weeks ago"
    }

    private struct NotificationGroup {
        let label: String
        let items: [NotificationEntry]
    }

    private static func grouped(_ entries: [NotificationEntry]) -> [NotificationGroup] {
        let now = Date()
        var today: [NotificationEntry] = []
        var thisWeek: [NotificationEntry] = []
        var earlier: [NotificationEntry] = []
        for entry in entries {
            let elapsed = now.timeIntervalSince(entry.time)
            if elapsed < 86400 { today.append(entry) }
            else if elapsed < 7 * 86400 { thisWeek.append(entry) }
            else { earlier.append(entry) }
        }
        return [
            NotificationGroup(label: "Today", items: today),
            NotificationGroup(label: "This Week", items: thisWeek),
            NotificationGroup(label: "Earlier", items: earlier),
        ].filter { !$0.items.isEmpty }
    }
}

#Preview {
    NotificationsView()
}
