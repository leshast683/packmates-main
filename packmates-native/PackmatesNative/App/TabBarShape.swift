import SwiftUI

/// A rounded-rect pill with a circular bite cut out of the top edge, so
/// the center FAB looks like it pokes up through the bar rather than
/// just floating above a flat edge. Built from two overlapping subpaths
/// combined with the even-odd fill rule — the part of the notch circle
/// that overlaps the rect is subtracted from it.
struct TabBarShape: Shape {
    var cornerRadius: CGFloat
    var notchRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        path.addEllipse(in: CGRect(
            x: rect.midX - notchRadius, y: rect.minY - notchRadius,
            width: notchRadius * 2, height: notchRadius * 2
        ))
        return path
    }
}
