import SwiftUI
import UIKit

/// A picture card in Discover that opens budgetcore.net.
///
/// Discover is the one tab that is already a feed of image cards rather
/// than someone's own data, so a full-width picture sits in the rhythm
/// instead of interrupting it. The alternatives were worse: Home is the
/// person's trip status, where anything commercial reads as clutter in
/// their own dashboard; Finish Packing is now the level-up celebration,
/// and stacking a promotion on a reward cheapens both; notifications
/// would turn a channel people need for trip reminders into spam.
///
/// Placed between Community Travelers and Inspiration — below the fold,
/// so it is not the first thing Discover says, but not buried either.
///
/// Renders nothing at all when the artwork is missing, rather than
/// showing an empty frame. A promotion that half-appears is worse than
/// one that doesn't.
struct PartnerAppCard: View {
    @Environment(\.openURL) private var openURL
    @State private var language = LanguageManager.shared

    private static let url = URL(string: "https://www.budgetcore.net")!
    /// Drop `partner_budgetcore.jpg` into Resources/DiscoverContent and
    /// register it; the card appears on its own once the file is there.
    private static let artwork = "partner_budgetcore"

    var body: some View {
        if let image = Self.bundledImage(Self.artwork) {
            Button {
                openURL(Self.url)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    /* 129pt is the banner's ratio at the card's width,
                       not a free choice — the frame has to match or
                       scaledToFill eats the logo off the top and the Try
                       BudgetCore button off the bottom. The artwork was
                       2:1 and is cropped to 2.5:1 before bundling, taking
                       only the empty band above the logo and the stone
                       below the button. Shorter than that needs the
                       banner laid out wider, not this one squeezed. */
                    Image(uiImage: image)
                        .resizable().scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 129)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(Brand.border, lineWidth: 1)
                        )

                    /* Said plainly rather than disguised. A recommendation
                       from a product someone already uses lands better
                       than an advert pretending not to be one — and it
                       warns that the tap leaves the app, since BudgetCore
                       is a website and this opens Safari. */
                    HStack(spacing: 4) {
                        Text(language.tr("discover.partner.byline"))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .font(.montserrat(.semibold, size: 10))
                    .foregroundStyle(Brand.textTertiary)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 40)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(language.tr("discover.partner.accessibility"))
            .accessibilityAddTraits(.isLink)
        }
    }

    private static var cache: UIImage??
    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = cache { return cached }
        let image = Bundle.main.url(forResource: name, withExtension: "jpg")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap(UIImage.init(data:))
        cache = .some(image)
        return image
    }
}
