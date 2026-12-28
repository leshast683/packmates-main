import SwiftUI
import UIKit

/// Port of notifications.html — branded header, a 4-card stats row, type
/// filter tabs, and frosted-glass grouped rows, replacing the earlier
/// bare-system-List placeholder. Presented as a sheet from Home's bell
/// icon (web has no equivalent "close" affordance since it's a full nav
/// page there, not a modal - this adds its own close button since a
/// sheet needs one).
struct NotificationsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = NotificationsViewModel()
    @State private var filter: FilterCategory = .all
    @State private var language = LanguageManager.shared

    enum FilterCategory: String, CaseIterable {
        case all, trip, packing, alert, social

        var labelKey: String {
            switch self {
            case .all: "notif.filter.all"
            case .trip: "notif.filter.trips"
            case .packing: "notif.filter.packingList"
            case .alert: "notif.filter.system"
            case .social: "notif.filter.community"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                statsRow
                filterBar
                if viewModel.isLoading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                } else if filteredGroups.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .padding(16)
            .padding(.bottom, 64)
        }
        .background(Brand.bg)
        .task { await viewModel.runChecksAndLoad() }
        /* The realtime social-event subscription used to be torn down when
           this sheet closed, because the sheet owned it. It belongs to the
           session now (NotificationChecks), the same way notifications.js's
           listener lives for the life of the page — closing the bell
           shouldn't stop the app noticing that someone joined your trip. */
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Brand.green.opacity(0.1))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.green.opacity(0.18), lineWidth: 1.5))
                        .frame(width: 52, height: 52)
                    Image(systemName: "bell").font(.system(size: 20)).foregroundStyle(Brand.green)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr("notif.title")).font(.blauerNue(.heavy, size: 19)).foregroundStyle(Brand.textPrimary)
                    Text(language.tr("notif.subtitle"))
                        .font(.montserrat(size: 10.5)).foregroundStyle(Brand.textTertiary)
                }
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Brand.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Brand.surface, in: Circle())
                    .overlay(Circle().stroke(Brand.border, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Stats row

    private var unreadCount: Int { viewModel.notifications.filter { !$0.read }.count }
    private var todayCount: Int { viewModel.notifications.filter { Self.group(for: $0.time) == .today }.count }
    private var weekCount: Int { viewModel.notifications.filter { Self.group(for: $0.time) == .week }.count }

    private var statsRow: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            unreadStatCard
            statCard(label: language.tr("notif.today"), meta: language.tr("notif.newLabel"), sub: language.tr("notif.latestUpdates"), count: todayCount, iconTint: Brand.green)
            statCard(label: language.tr("notif.thisWeek"), meta: language.tr("notif.thisWeek"), sub: language.tr("notif.recentActivity"), count: weekCount, iconTint: Brand.green)
            allClearCard
        }
    }

    private var unreadStatCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 14)).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                Text("\(unreadCount)").font(.blauerNue(.heavy, size: 22)).foregroundStyle(.white)
            }
            Text(language.tr("notif.stats.unread")).font(.montserrat(.semibold, size: 12)).foregroundStyle(.white.opacity(0.95))
            Text(unreadCount > 0 ? language.tr("notif.hasNewUpdates") : language.tr("notif.allCaughtUp"))
                .font(.montserrat(size: 10)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            LinearGradient(colors: [Color(hex: "3d7018"), Brand.green, Brand.green2], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .shadow(color: Brand.green.opacity(0.35), radius: 10, y: 4)
    }

    private func statCard(label: String, meta: String, sub: String, count: Int, iconTint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(meta.uppercased()).font(.montserrat(.heavy, size: 9)).tracking(0.8).foregroundStyle(Brand.textTertiary)
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 13)).foregroundStyle(iconTint)
                    .frame(width: 30, height: 30)
                    .background(iconTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                Text("\(count)").font(.blauerNue(.heavy, size: 20)).foregroundStyle(Brand.textPrimary)
            }
            Text(label).font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textSecondary)
            Text(sub).font(.montserrat(size: 9.5)).foregroundStyle(Brand.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
    }

    private var allClearCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(.white)
            Text(language.tr("notif.allClear")).font(.montserrat(.bold, size: 13)).foregroundStyle(.white)
            Text(language.tr("notif.allCaughtUp")).font(.montserrat(size: 9.5)).foregroundStyle(.white.opacity(0.75))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .bottomLeading)
        .frame(height: 96)
        .background { artwork(fallback: Color(hex: "b8dcc8"), shade: 0.72) }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Filter bar

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(FilterCategory.allCases, id: \.self) { category in
                        Button { filter = category } label: {
                            Text(language.tr(category.labelKey))
                                .font(.montserrat(.semibold, size: 11.5))
                                .foregroundStyle(filter == category ? .white : Brand.textSecondary)
                                .padding(.horizontal, 13).padding(.vertical, 7)
                                .background(filter == category ? Brand.textPrimary : Brand.surface, in: Capsule())
                                .overlay(Capsule().stroke(filter == category ? Color.clear : Brand.border, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 8) {
                Button { Task { await viewModel.markAllRead() } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                        Text(language.tr("notif.markAllRead")).font(.montserrat(.semibold, size: 11.5))
                    }
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                Spacer()
                Button { Task { await viewModel.clearAll() } } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13)).foregroundStyle(Brand.textTertiary)
                        .frame(width: 34, height: 34)
                        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: List

    private enum TimeGroup { case today, week, earlier }

    private static func group(for date: Date) -> TimeGroup {
        let elapsed = Date().timeIntervalSince(date)
        if elapsed < 86400 { return .today }
        if elapsed < 7 * 86400 { return .week }
        return .earlier
    }

    /// Port of TYPE_FILTER - a notification's filter bucket isn't always
    /// its own literal type (e.g. "weather" groups under "Trips", "join"
    /// groups under "Community").
    private static func filterCategory(for type: NotificationType) -> FilterCategory {
        switch type {
        case .trip, .weather: .trip
        case .packing: .packing
        case .reminder, .alert, .achievement: .alert
        case .social, .join: .social
        }
    }

    private var filteredNotifications: [NotificationEntry] {
        guard filter != .all else { return viewModel.notifications }
        return viewModel.notifications.filter { Self.filterCategory(for: $0.type) == filter }
    }

    private struct Group { let label: String; let items: [NotificationEntry] }

    private var filteredGroups: [Group] {
        let entries = filteredNotifications
        let today = entries.filter { Self.group(for: $0.time) == .today }
        let week = entries.filter { Self.group(for: $0.time) == .week }
        let earlier = entries.filter { Self.group(for: $0.time) == .earlier }
        return [
            Group(label: language.tr("notif.today"), items: today),
            Group(label: language.tr("notif.thisWeek"), items: week),
            Group(label: language.tr("notif.earlier"), items: earlier),
        ].filter { !$0.items.isEmpty }
    }

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(filteredGroups, id: \.label) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.label).font(.blauerNue(.heavy, size: 13)).foregroundStyle(Brand.textTertiary)
                    VStack(spacing: 10) {
                        ForEach(group.items) { entry in
                            row(entry)
                        }
                    }
                }
            }
        }
    }

    private func row(_ entry: NotificationEntry) -> some View {
        Button {
            Task { await viewModel.markRead(entry) }
        } label: {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13).fill(Self.tint(for: entry.type).opacity(0.16))
                    if let uiImage = Self.bundledImage(Self.iconName(for: entry.type)) {
                        Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 24, height: 24)
                    }
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text((try? AttributedString(markdown: entry.text)) ?? AttributedString(entry.text))
                        .font(.montserrat(entry.read ? .regular : .semibold, size: 13))
                        .foregroundStyle(entry.read ? Brand.textSecondary : Brand.textPrimary)
                    Text(Self.relativeTime(from: entry.time))
                        .font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                }

                Spacer()

                Circle()
                    .fill(entry.read ? Brand.border : Brand.green)
                    .frame(width: 9, height: 9)
            }
            .padding(14)
            .background(
                entry.read ? Brand.surface.opacity(0.7) : Brand.green.opacity(0.1),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(entry.read ? Brand.border : Brand.green.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("notif.emptyTitle")).font(.blauerNue(.heavy, size: 19)).foregroundStyle(.white)
            Text(language.tr("notif.emptySubtitle"))
                .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: 260, alignment: .leading)
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 260)
        .background { artwork(fallback: Brand.navyDeep, shade: 0.68) }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    /// The backdrop both of those cards sit on: the artwork, darkened from
    /// the left so white text stays readable over it.
    ///
    /// In `.background` rather than at the bottom of a ZStack, which is
    /// what pushed this whole screen sideways. `scaledToFill` answers a
    /// proposed size with whatever size actually COVERS it, and for a
    /// 700×384 image filling a 260pt-tall box that answer is 474pt wide.
    /// `.frame(maxWidth: .infinity)` doesn't clamp that — maxWidth only
    /// stretches a child that wants less, it can't shrink one that wants
    /// more — so the card reported 474 inside a 402pt sheet, the VStack
    /// above it took that width, and every row from the bell icon down
    /// was laid out against a column wider than the screen and clipped at
    /// both edges. A background is sized by its host and never reports
    /// back, so the overflow stays where it belongs: behind the clip.
    @ViewBuilder
    private func artwork(fallback: Color, shade: Double) -> some View {
        ZStack {
            if let uiImage = Self.bundledImage("notif_empty_bg") {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                fallback
            }
            LinearGradient(colors: [.black.opacity(shade), .black.opacity(shade * 0.35), .clear],
                           startPoint: .leading, endPoint: .trailing)
        }
    }

    // MARK: Type -> icon/tint/time helpers

    fileprivate static func iconName(for type: NotificationType) -> String {
        switch type {
        case .trip: "notif_trip"
        case .packing: "notif_packing"
        case .reminder: "notif_reminder"
        case .alert: "notif_alert"
        case .social: "notif_social"
        case .achievement: "notif_achievement"
        case .weather: "notif_weather"
        case .join: "notif_join"
        }
    }

    fileprivate static func tint(for type: NotificationType) -> Color {
        switch type {
        case .trip, .packing: Brand.green
        case .reminder, .social, .weather, .join: Brand.navyMid
        case .alert: Brand.tealA
        case .achievement: Color(hex: "d9a406")
        }
    }

    private static func relativeTime(from date: Date) -> String {
        let lang = LanguageManager.shared
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 { return lang.tr("notif.time.justNow") }
        if seconds < 3600 { return lang.tr("notif.time.minutesAgo", ["m": "\(Int(seconds / 60))"]) }
        if seconds < 86400 {
            let hours = Int(seconds / 3600)
            return lang.tr(hours == 1 ? "notif.time.hourSingular" : "notif.time.hourPlural", ["h": "\(hours)"])
        }
        if seconds < 7 * 86400 {
            let days = Int(seconds / 86400)
            return lang.tr(days == 1 ? "notif.time.daySingular" : "notif.time.dayPlural", ["d": "\(days)"])
        }
        let weeks = Int(seconds / (7 * 86400))
        return lang.tr(weeks == 1 ? "notif.time.weekSingular" : "notif.time.weekPlural", ["w": "\(weeks)"])
    }

    private static var imageCache: [String: UIImage] = [:]

    fileprivate static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        for ext in ["png", "jpg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                imageCache[name] = image
                return image
            }
        }
        return nil
    }
}

#Preview {
    NotificationsView()
}

// MARK: - Toast

/// Port of notifications.js's `showToast()`: the moment a notification is
/// accepted into the feed, a card slides down from the top of whatever
/// screen you're on. Without it the app could only tell you about
/// something by the bell quietly gaining a row you had to go looking for.
///
/// Rendered by MainTabView so it sits above every tab and the tab bar.
struct NotificationToast: View {
    let entry: NotificationEntry
    let onTap: () -> Void
    let onDismiss: () -> Void

    @State private var language = LanguageManager.shared

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(NotificationsView.tint(for: entry.type).opacity(0.16))
                    if let uiImage = NotificationsView.bundledImage(NotificationsView.iconName(for: entry.type)) {
                        Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 22, height: 22)
                    }
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr(Self.typeLabelKey(entry.type)))
                        .font(.montserrat(.heavy, size: 10)).tracking(0.7)
                        .foregroundStyle(NotificationsView.tint(for: entry.type))
                    Text((try? AttributedString(markdown: entry.text)) ?? AttributedString(entry.text))
                        .font(.montserrat(.semibold, size: 12.5))
                        .foregroundStyle(Brand.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                }

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.16), radius: 16, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        // Swipe it away, the way a real notification banner behaves.
        .gesture(DragGesture(minimumDistance: 18).onEnded { value in
            if value.translation.height < -10 { onDismiss() }
        })
    }

    private static func typeLabelKey(_ type: NotificationType) -> String {
        "notif.type.\(type.rawValue)"
    }
}
