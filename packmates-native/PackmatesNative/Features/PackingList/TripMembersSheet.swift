import SwiftUI

/// Who is on this trip, and — if you own it — adding and removing them.
///
/// Port of tripPreview.html's members panel. The app has shown trip
/// members as a read-only row of avatars since it was written, while the
/// website let an owner add a packmate straight to a trip and remove
/// someone with a ✕. The strings for all of it were already translated in
/// Translations.swift, used by nothing.
///
/// Both actions are owner-only here, matching web's `_isTripOwner` gate —
/// and the RPCs behind them check ownership server-side too, so this is a
/// courtesy rather than the control.
struct TripMembersSheet: View {
    let trip: Trip
    /// Called after any change, so the screen underneath can re-read.
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var language = LanguageManager.shared

    @State private var members: [TripRepository.TripMember] = []
    @State private var packmates: [TripRepository.Packmate] = []
    @State private var myUserId: UUID?
    @State private var isLoading = true
    @State private var busyUserId: UUID?
    @State private var pendingRemoval: TripRepository.TripMember?
    @State private var errorMessage: String?

    private let tripRepository = TripRepository()

    private var isOwner: Bool {
        guard let myUserId else { return false }
        return members.first { $0.isOwner }?.userId == myUserId
    }

    /// Packmates not already on this trip — web builds the same list by
    /// subtracting the members from `get_my_packmates`.
    private var addable: [TripRepository.Packmate] {
        let onTrip = Set(members.map(\.userId))
        return packmates.filter { !onTrip.contains($0.userId) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Brand.bg.ignoresSafeArea()
                if isLoading {
                    ProgressView().tint(Brand.green)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            memberList
                            if isOwner, !addable.isEmpty { addSection }
                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.montserrat(size: 12)).foregroundStyle(Color(hex: "c0392b"))
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(language.tr("tripPreview.tripMembers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("profile.deleteModal.cancel")) { dismiss() }
                        .font(.montserrat(.medium, size: 14))
                }
            }
        }
        .task { await load() }
        .confirmationDialog(
            pendingRemoval.map {
                language.tr("tripPreview.confirmRemoveMember",
                            ["name": $0.name ?? language.tr("tripPreview.thisPackmate")])
            } ?? "",
            isPresented: .init(get: { pendingRemoval != nil },
                               set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { member in
            Button(language.tr("tripPreview.removeFromTripTitle"), role: .destructive) {
                Task { await remove(member) }
            }
            Button(language.tr("profile.deleteModal.cancel"), role: .cancel) {}
        }
    }

    private var memberList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(members) { member in
                HStack(spacing: 12) {
                    avatar(name: member.name, image: member.avatar)
                    Text(member.name ?? language.tr("tripPreview.aPackmate"))
                        .font(.montserrat(.medium, size: 13.5)).foregroundStyle(Brand.textPrimary)
                    if member.isOwner {
                        Text(language.tr("tripPreview.owner"))
                            .font(.montserrat(.semibold, size: 10)).foregroundStyle(Brand.textTertiary)
                    }
                    Spacer()
                    // Never on yourself, and never when you don't own the
                    // trip — same two conditions web applies.
                    if isOwner, member.userId != myUserId {
                        Button {
                            pendingRemoval = member
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "c0392b"))
                                .frame(width: 28, height: 28)
                                .background(Brand.bg, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .disabled(busyUserId != nil)
                        .accessibilityLabel(
                            language.tr("tripPreview.removeFromTripAriaLabel",
                                        ["name": member.name ?? language.tr("tripPreview.aPackmate")])
                        )
                    }
                }
                .padding(12)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
            }
        }
    }

    private var addSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("tripPreview.addPackmateBtn").uppercased())
                .font(.montserrat(.bold, size: 10)).tracking(0.8).foregroundStyle(Brand.textTertiary)
            ForEach(addable) { packmate in
                HStack(spacing: 12) {
                    avatar(name: packmate.name, image: packmate.avatar)
                    Text(packmate.name ?? language.tr("tripPreview.aPackmate"))
                        .font(.montserrat(.medium, size: 13.5)).foregroundStyle(Brand.textPrimary)
                    Spacer()
                    Button {
                        Task { await add(packmate) }
                    } label: {
                        Text(language.tr(busyUserId == packmate.userId
                                         ? "tripPreview.adding" : "tripPreview.add"))
                            .font(.montserrat(.bold, size: 11.5)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Brand.green, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(busyUserId != nil)
                }
                .padding(12)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
            }
        }
    }

    private func avatar(name: String?, image: String?) -> some View {
        ZStack {
            Circle().fill(Brand.navyMid.opacity(0.15))
            if let image, let data = Data(base64Encoded: image.components(separatedBy: ",").last ?? ""),
               let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill().clipShape(Circle())
            } else {
                Text(String((name ?? "?").trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.navy)
            }
        }
        .frame(width: 34, height: 34)
    }

    // MARK: - Actions

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        myUserId = try? await supabase.auth.session.user.id
        members = (try? await tripRepository.fetchTripMembers(tripId: trip.id)) ?? []
        // Only an owner can act on this list, so only an owner needs it.
        if isOwner {
            packmates = (try? await tripRepository.fetchMyPackmates()) ?? []
        }
    }

    private func add(_ packmate: TripRepository.Packmate) async {
        busyUserId = packmate.userId
        defer { busyUserId = nil }
        errorMessage = nil
        do {
            try await tripRepository.addPackmate(tripId: trip.id, userId: packmate.userId)
            members = (try? await tripRepository.fetchTripMembers(tripId: trip.id)) ?? members
            onChanged()
        } catch {
            ErrorLogService.shared.report(error, page: "TripMembers.add")
            errorMessage = language.tr("tripPreview.addPackmateError")
        }
    }

    private func remove(_ member: TripRepository.TripMember) async {
        busyUserId = member.userId
        defer { busyUserId = nil }
        errorMessage = nil
        do {
            try await tripRepository.removeMember(tripId: trip.id, userId: member.userId)
            members = (try? await tripRepository.fetchTripMembers(tripId: trip.id)) ?? members
            onChanged()
        } catch {
            ErrorLogService.shared.report(error, page: "TripMembers.remove")
            errorMessage = language.tr("tripPreview.removeMemberError")
        }
    }
}
