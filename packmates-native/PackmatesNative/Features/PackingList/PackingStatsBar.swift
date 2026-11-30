import SwiftUI

/// Port of packing-list.css's `.pl-stats-bar` — the REAL mobile view.
/// `.pl-progress-wrap` (a green progress bar + percentage) only exists
/// above 768px; below that it's `display:none`, replaced by this
/// Packed/Total/Remaining stat row instead, so the phone app should match
/// this, not the desktop-only bar.
struct PackingStatsBar: View {
    let packed: Int
    let total: Int

    private var remaining: Int { max(0, total - packed) }

    var body: some View {
        HStack(spacing: 20) {
            stat(value: packed, label: "PACKED")
            Divider().frame(height: 32)
            stat(value: total, label: "TOTAL")
            Divider().frame(height: 32)
            stat(value: remaining, label: "REMAINING")
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(Brand.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func stat(value: Int, label: String) -> some View {
        VStack(spacing: 1) {
            Text("\(value)").font(.blauerNue(.heavy, size: 24)).foregroundStyle(Brand.textPrimary)
            Text(label).font(.montserrat(.bold, size: 9)).tracking(1.2).foregroundStyle(Brand.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }
}
