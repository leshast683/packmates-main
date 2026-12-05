import SwiftUI

/// Order/behavior still matches lib/capacitor-nav.js's native-only bottom
/// nav (Home, Discover, New Trip as a raised center FAB, Packing,
/// Profile), but the visual treatment here is a floating glass pill per
/// explicit design direction — not a literal CSS port like the rest of
/// the app.
struct CustomTabBar: View {
    @Environment(TabRouter.self) private var tabRouter
    @State private var language = LanguageManager.shared

    private let barHeight: CGFloat = 72
    private let notchRadius: CGFloat = 34
    private let fabRadius: CGFloat = 28

    /// How far the FAB's own top rises above the bar's top edge — reserved
    /// as real top padding (not just a visual `.offset`) so scrolled
    /// content stops short of it instead of colliding with it.
    private var fabRise: CGFloat { fabRadius * 0.75 }

    var body: some View {
        ZStack(alignment: .top) {
            TabBarShape(cornerRadius: barHeight / 2, notchRadius: notchRadius)
                .fill(Brand.navyDeep, style: FillStyle(eoFill: true))
                .frame(height: barHeight)
                .padding(.top, fabRise)

            HStack(spacing: 0) {
                tabButton(.home, systemImage: "house", label: language.tr("nav.home"))
                tabButton(.discover, systemImage: "safari", label: language.tr("nav.discover"))
                VStack(spacing: 2) {
                    Color.clear.frame(width: 22, height: 22)
                    Text(language.tr("nav.newTrip"))
                        .font(.montserrat(.medium, size: 9))
                        .foregroundStyle(.white)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                tabButton(.packing, label: language.tr("nav.packing")) { BackpackIcon() }
                tabButton(.profile, systemImage: "person", label: language.tr("nav.profile"))
            }
            .padding(.horizontal, 10)
            .frame(height: barHeight)
            .padding(.top, fabRise)

            fabButton
                .offset(y: fabRise - fabRadius)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func tabButton(_ tab: TabRouter.Tab, systemImage: String, label: String) -> some View {
        tabButton(tab, label: label) {
            Image(systemName: systemImage).font(.system(size: 20, weight: .regular))
        }
    }

    private func tabButton<Icon: View>(_ tab: TabRouter.Tab, label: String, @ViewBuilder icon: () -> Icon) -> some View {
        let isActive = tabRouter.selected == tab
        return Button {
            tabRouter.selected = tab
        } label: {
            VStack(spacing: 2) {
                icon()
                    .frame(width: 22, height: 22)
                    .foregroundStyle(isActive ? Brand.green : .white.opacity(0.5))
                Text(label)
                    .font(.montserrat(.medium, size: 9))
                    .foregroundStyle(isActive ? .white : .white.opacity(0.5))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background {
                if isActive {
                    Capsule().fill(Brand.green.opacity(0.22))
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var fabButton: some View {
        Button {
            tabRouter.selected = .newTrip
        } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Brand.green, Brand.greenDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: fabRadius * 2, height: fabRadius * 2)
                    .overlay(Circle().stroke(Brand.navyDeep, lineWidth: 5))
                    .shadow(color: Brand.greenDark.opacity(0.5), radius: 10, y: 4)
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
    }
}
