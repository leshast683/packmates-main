import SwiftUI

/// Port of joinTrip.html: preview the trip behind an invite code, then
/// join it. Reached from a packmatesai.com/joinTrip.html universal link —
/// tapping a shared invite in Messages used to bounce the recipient to
/// Safari even with the app installed.
///
/// Previews first, always. `preview_trip_by_code` is a read-only RPC, so
/// the person sees which trip they are about to be added to before they
/// are added to it, rather than finding out afterwards.
struct JoinTripSheet: View {
    let inviteCode: String
    /// Hands back the joined trip so the caller can refresh and navigate.
    let onJoined: (OwnedTrip) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var language = LanguageManager.shared
    @State private var preview: TripRepository.TripPreview?
    @State private var state: LoadState = .loading
    @State private var isJoining = false

    private enum LoadState: Equatable {
        case loading, ready, notFound, failed
    }

    private let tripRepository = TripRepository()

    var body: some View {
        NavigationStack {
            ZStack {
                Brand.bg.ignoresSafeArea()
                switch state {
                case .loading: loadingState
                case .ready:   if let preview { readyState(preview) }
                case .notFound: message(
                    title: language.tr("joinTrip.notFoundTitle"),
                    body: language.tr("joinTrip.invalidCode")
                )
                case .failed: message(
                    title: language.tr("joinTrip.errorTitle"),
                    body: language.tr("joinTrip.joinError")
                )
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("profile.deleteModal.cancel")) { dismiss() }
                        .font(.montserrat(.medium, size: 14))
                }
            }
            .navigationTitle(language.tr("joinTrip.title"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .task { await load() }
    }

    private var loadingState: some View {
        VStack(spacing: 14) {
            ProgressView().tint(Brand.green)
            Text(language.tr("joinTrip.checking"))
                .font(.montserrat(size: 13)).foregroundStyle(Brand.textSecondary)
        }
    }

    private func readyState(_ preview: TripRepository.TripPreview) -> some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)

            Image(systemName: "person.2.fill")
                .font(.system(size: 26)).foregroundStyle(Brand.greenDark)
                .frame(width: 66, height: 66)
                .background(Brand.green.opacity(0.14), in: Circle())

            VStack(spacing: 6) {
                Text(language.tr("joinTrip.invitedTo"))
                    .font(.montserrat(.semibold, size: 12)).foregroundStyle(Brand.textTertiary)
                Text(preview.destination)
                    .font(.blauerNue(.heavy, size: 24)).foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)
                if let dates = dateRange(preview) {
                    Text(dates).font(.montserrat(size: 13)).foregroundStyle(Brand.textSecondary)
                }
                if let travelers = preview.travelers {
                    Text(travelers == 1
                         ? language.tr("joinTrip.oneTraveler")
                         : language.tr("joinTrip.manyTravelers", ["count": "\(travelers)"]))
                        .font(.montserrat(size: 12)).foregroundStyle(Brand.textTertiary)
                }
            }

            Spacer(minLength: 0)

            Button {
                Task { await join() }
            } label: {
                HStack(spacing: 8) {
                    if isJoining { ProgressView().tint(.white) }
                    Text(language.tr(isJoining ? "joinTrip.joining" : "joinTrip.joinTripBtn"))
                        .font(.montserrat(.bold, size: 14)).foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Brand.green, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(isJoining)
        }
        .padding(24)
    }

    private func message(title: String, body: String) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.blauerNue(.heavy, size: 19)).foregroundStyle(Brand.textPrimary)
            Text(body)
                .font(.montserrat(size: 13)).foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
    }

    private func dateRange(_ preview: TripRepository.TripPreview) -> String? {
        guard let from = preview.fromDate, let to = preview.toDate else { return nil }
        return "\(HeroCardView.display(from)) – \(HeroCardView.display(to))"
    }

    private func load() async {
        do {
            preview = try await tripRepository.previewTrip(byCode: inviteCode)
            state = preview == nil ? .notFound : .ready
        } catch {
            state = .failed
        }
    }

    private func join() async {
        isJoining = true
        defer { isJoining = false }
        guard let owned = try? await tripRepository.joinTrip(byCode: inviteCode) else {
            state = .failed
            return
        }
        /* Same one-off entry joinTrip.html pushes, so the trip you just
           joined shows up in the feed rather than only in the list. */
        await NotificationChecks.shared.record(
            type: .join,
            text: language.tr("joinTrip.joinedNotification", ["destination": owned.trip.destination]),
            tripName: owned.trip.name ?? owned.trip.destination,
            dedupId: "joined_\(owned.trip.id)"
        )
        onJoined(owned)
        dismiss()
    }
}
