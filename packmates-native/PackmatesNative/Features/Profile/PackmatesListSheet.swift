import SwiftUI
import UIKit

/// Port of profile.html's #pmListBackdrop / .pm-list-modal — app-icon +
/// "Packmates AI" header with a count pill and an inline close button, then
/// a scrollable body of individually-rounded `.pm-item` cards (gradient
/// avatar, name, shared-trip stat), matching the web CSS 1:1. Data comes
/// from TripRepository.fetchMyPackmates() (the same `get_my_packmates` RPC
/// auth.js's DB.getMyPackmates calls); the web version's "+ Packmate"
/// followed-demo-travelers merge isn't ported — this lists real packmates
/// only.
struct PackmatesListSheet: View {
    @Bindable var viewModel: ProfileViewModel
    let onDismiss: () -> Void
    @State private var language = LanguageManager.shared
    @State private var selectedPackmate: (packmate: TripRepository.Packmate, colorIndex: Int)?
    /// Backs the full Community Travelers profile card: a packmate who has
    /// `discoverable` on is the *same person* as their Discover entry, so
    /// tapping them opens that same rich profile rather than a stripped-down
    /// duplicate. Packmates who aren't discoverable fall back to
    /// PackmateProfileSheet (web's `.tp-real-mode`).
    @State private var discover = DiscoverViewModel()
    @State private var selectedTraveler: CommunityTraveler?

    /// Verbatim PM_AVATAR_COLORS from profile.html, cycled by row index.
    private static let avatarGradients: [[String]] = [
        ["667eea", "764ba2"], ["4facfe", "00f2fe"], ["f7971e", "ffd200"],
        ["7cc63e", "4d8225"], ["e74c3c", "c0392b"], ["1abc9c", "16a085"],
    ]

    var body: some View {
        ZStack {
            // .pm-list-backdrop: rgba(10,18,30,.55) over a blur(6px)
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color(hex: "0a121e").opacity(0.55)
            }
            .ignoresSafeArea()
            .onTapGesture { onDismiss() }

            modal
                .padding(.horizontal, 20)

            // Port of openRealPackmateModal() — the traveler profile card
            // in web's "real mode", shown over the list rather than
            // replacing it.
            if let selected = selectedPackmate {
                PackmateProfileSheet(
                    packmate: selected.packmate,
                    gradient: Self.avatarGradients[selected.colorIndex % Self.avatarGradients.count],
                    onDismiss: { selectedPackmate = nil }
                )
                .transition(.opacity)
            }

            if let traveler = selectedTraveler {
                ZStack {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .onTapGesture { selectedTraveler = nil }

                    TravelerDetailView(traveler: traveler, viewModel: discover) {
                        selectedTraveler = nil
                    }
                    .background(Brand.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
                    .padding(.horizontal, 16)
                    /* Matches how Discover presents the same view rather
                       than an even 60/60. The card is sized by what is
                       left after this padding, so a flat 60 made it
                       taller than its content needed — hence the empty
                       stretch under Favourite Destinations — and left its
                       bottom edge almost against the tab bar. */
                    .padding(.top, 50)
                    .padding(.bottom, 100)
                }
                .transition(.opacity)
            }
        }
        .task { await discover.load() }
        .animation(.easeOut(duration: 0.2), value: selectedPackmate?.packmate.id)
        .animation(.easeOut(duration: 0.2), value: selectedTraveler?.id)
    }

    private var modal: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Brand.border).frame(height: 1)
            listBody
        }
        // Width-only constraint: `.frame(maxHeight:)` here would expand the
        // card to that height whenever the proposal exceeds it (SwiftUI's
        // `max` frame semantics), leaving the header/rows centered in a
        // mostly-empty card. The 80vh cap lives on the scrolling branch of
        // `listBody` instead, so the card itself always hugs its content.
        .frame(maxWidth: 420)
        .background(Brand.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.22), radius: 32, y: 24)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image("LaunchIcon")
                .resizable().scaledToFill()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text("Packmates AI")
                .font(.blauerNue(.heavy, size: 17))
                .foregroundStyle(Brand.textPrimary)

            Spacer(minLength: 8)

            Text(language.tr(viewModel.statPackmates == 1 ? "profile.packmates.countSingular" : "profile.packmates.countPlural", ["count": "\(viewModel.statPackmates)"]))
                .font(.montserrat(.semibold, size: 11.5))
                .foregroundStyle(Brand.textTertiary)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Brand.bg, in: Capsule())

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Brand.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Brand.bg, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 16)
    }

    // MARK: Body

    @ViewBuilder
    private var listBody: some View {
        if viewModel.isLoadingPackmates {
            ProgressView().frame(maxWidth: .infinity).padding(40)
        } else if viewModel.packmates.isEmpty && viewModel.followedTravelers.isEmpty {
            emptyState
        } else {
            // Mirrors the web's flex-column body: grows only as tall as its
            // rows need, and only starts scrolling once they exceed the
            // modal's 80vh cap (a bare ScrollView would always stretch to
            // fill that cap, leaving a mostly-empty card for 1-2 packmates).
            ViewThatFits(in: .vertical) {
                rowsStack
                ScrollView(showsIndicators: false) { rowsStack }
                    .frame(maxHeight: UIScreen.main.bounds.height * 0.62)
            }
        }
    }

    private var rowsStack: some View {
        VStack(spacing: 8) {
            ForEach(Array(viewModel.packmates.enumerated()), id: \.element.id) { index, packmate in
                Button {
                    if let traveler = discover.travelers.first(where: { $0.userId == packmate.userId }) {
                        selectedTraveler = traveler
                    } else {
                        selectedPackmate = (packmate, index)
                    }
                } label: {
                    packmateRow(packmate, colorIndex: index)
                }
                .buttonStyle(.plain)
            }

            /* The Discover follows, after the real packmates. Without
               these the header's count (which includes them) and this
               list disagreed — 9 in the pill, "No packmates yet" below. */
            ForEach(Array(viewModel.followedTravelers.enumerated()), id: \.element.id) { index, traveler in
                Button { selectedTraveler = traveler } label: {
                    followedRow(traveler, colorIndex: viewModel.packmates.count + index)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
    }

    /// A followed Community Traveler reuses the real packmate row's shape;
    /// only the subtitle differs, since there's no shared-trip count.
    private func followedRow(_ traveler: CommunityTraveler, colorIndex: Int) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: Self.avatarGradients[colorIndex % Self.avatarGradients.count].map { Color(hex: $0) },
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                Text(String(traveler.name.prefix(1)).uppercased())
                    .font(.blauerNue(.bold, size: 15)).foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(traveler.name.firstNameWithLastInitial)
                    .font(.montserrat(.semibold, size: 13.5)).foregroundStyle(Brand.textPrimary)
                Text(traveler.city)
                    .font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.textTertiary)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(Brand.bg, in: RoundedRectangle(cornerRadius: 12))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.2")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Brand.border)
            Text(language.tr("profile.packmates.noneYet"))
                .font(.montserrat(size: 13.5))
                .foregroundStyle(Brand.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40).padding(.horizontal, 20)
    }

    /// Port of `.pm-item` — its own rounded card on Brand.bg, not a flat
    /// divider-separated row.
    private func packmateRow(_ packmate: TripRepository.Packmate, colorIndex: Int) -> some View {
        HStack(spacing: 12) {
            avatarView(packmate, colorIndex: colorIndex)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text(packmate.name?.isEmpty == false ? packmate.name!.firstNameWithLastInitial : language.tr("tripPreview.aPackmate"))
                    .font(.montserrat(.bold, size: 14))
                    .foregroundStyle(Brand.textPrimary)
                    .lineLimit(1)

                // .pm-item-stat: the count renders bold/dark (`<strong>`),
                // the trailing word muted.
                (Text("\(packmate.sharedTripCount)").font(.montserrat(.bold, size: 10.5)).foregroundStyle(Brand.textPrimary)
                    + Text(" ").font(.montserrat(.semibold, size: 10.5))
                    + Text(language.tr(packmate.sharedTripCount == 1 ? "profile.packmates.sharedTripWordSingular" : "profile.packmates.sharedTripWordPlural"))
                        .font(.montserrat(.semibold, size: 10.5)).foregroundStyle(Brand.textTertiary))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Brand.bg, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func avatarView(_ packmate: TripRepository.Packmate, colorIndex: Int) -> some View {
        let colors = Self.avatarGradients[colorIndex % Self.avatarGradients.count]
        ZStack {
            if let avatar = packmate.avatar, let data = Data(base64Encoded: avatar.components(separatedBy: ",").last ?? ""), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color(hex: colors[0]), Color(hex: colors[1])], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(String((packmate.name?.isEmpty == false ? packmate.name! : "?").prefix(1)).uppercased())
                    .font(.blauerNue(.heavy, size: 16))
                    .foregroundStyle(.white)
            }
        }
        .clipShape(Circle())
    }
}

/// Port of profile.html's openRealPackmateModal() — the shared .tp-modal
/// in `.tp-real-mode`, which hides every section the app has no real data
/// for (follow button, location, bio, stats row, chips, trips list) and
/// keeps just the gradient header, avatar, name and shared-trip count.
private struct PackmateProfileSheet: View {
    let packmate: TripRepository.Packmate
    let gradient: [String]
    let onDismiss: () -> Void
    @State private var language = LanguageManager.shared

    private var gradientFill: LinearGradient {
        LinearGradient(colors: [Color(hex: gradient[0]), Color(hex: gradient[1])],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        ZStack {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color(hex: "0a121e").opacity(0.55)
            }
            .ignoresSafeArea()
            .onTapGesture { onDismiss() }

            card.padding(.horizontal, 20)
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            // .tp-header: the avatar's own gradient stands in for the
            // Pexels cover photo real members don't have.
            gradientFill
                .frame(height: 120)
                .overlay(LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .topTrailing) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(14)
                }

            VStack(spacing: 8) {
                avatar
                    .frame(width: 96, height: 96)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Brand.surface, lineWidth: 4))
                    .offset(y: -52)
                    .padding(.bottom, -44)

                Text(packmate.name?.isEmpty == false ? packmate.name!.firstNameWithLastInitial : language.tr("tripPreview.aPackmate"))
                    .font(.montserrat(.bold, size: 19))
                    .foregroundStyle(Brand.textPrimary)

                Text("🤝 \(packmate.sharedTripCount) \(language.tr(packmate.sharedTripCount == 1 ? "profile.packmates.sharedTripWordSingular" : "profile.packmates.sharedTripWordPlural"))")
                    .font(.montserrat(.semibold, size: 12.5))
                    .foregroundStyle(Brand.textTertiary)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: 420)
        .background(Brand.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.22), radius: 32, y: 24)
    }

    @ViewBuilder
    private var avatar: some View {
        ZStack {
            if let avatarData = packmate.avatar, let data = Data(base64Encoded: avatarData.components(separatedBy: ",").last ?? ""), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                gradientFill
                Text(String((packmate.name?.isEmpty == false ? packmate.name! : "?").prefix(1)).uppercased())
                    .font(.blauerNue(.heavy, size: 32))
                    .foregroundStyle(.white)
            }
        }
    }
}
