import SwiftUI

/// Port of lib/capacitor-nav.js's native-app-only bottom nav tweak: New
/// Trip is pulled out of its natural DOM position and re-inserted as a
/// bigger, raised, centered FAB — SwiftUI's stock `TabView` can't do this,
/// so this is a fully custom bar instead. Order/icons/colors match that
/// script + style.css's `.bottom-nav`/`.bn-btn`/`.bn-fab` exactly: Home,
/// Discover, New Trip (center FAB), Packing, Profile — green for the
/// active state, not the app's general teal accent.
struct CustomTabBar: View {
    @Environment(TabRouter.self) private var tabRouter

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home, systemImage: "house", label: "Home")
            tabButton(.discover, systemImage: "safari", label: "Discover")
            fabButton
            tabButton(.packing, systemImage: "checklist", label: "Packing")
            tabButton(.profile, systemImage: "person", label: "Profile")
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Brand.navyDeep.opacity(0.65))
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .environment(\.colorScheme, .dark)
    }

    private func tabButton(_ tab: TabRouter.Tab, systemImage: String, label: String) -> some View {
        let isActive = tabRouter.selected == tab
        return Button {
            tabRouter.selected = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(isActive ? Brand.green : .white.opacity(0.45))
                Text(label)
                    .font(.montserrat(.medium, size: 9))
                    .foregroundStyle(isActive ? .white : .white.opacity(0.45))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var fabButton: some View {
        Button {
            tabRouter.selected = .newTrip
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: "5faf2e"), Color(hex: "4a8a24")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(Circle().stroke(Brand.navyDeep, lineWidth: 5))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color(hex: "4a8c24").opacity(0.5), radius: 10, y: 5)
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }
                .offset(y: -22)
                Text("New Trip")
                    .font(.montserrat(.medium, size: 9))
                    .foregroundStyle(.white)
                    .offset(y: -14)
            }
            .frame(width: 74)
        }
        .buttonStyle(.plain)
    }
}
