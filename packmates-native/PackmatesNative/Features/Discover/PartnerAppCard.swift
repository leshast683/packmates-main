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
                VStack(spacing: 8) {
                    /* Fit, not fill, and no fixed height. The artwork's
                       Try BudgetCore button sits 3px from its bottom edge
                       and the logo close to its top, so any frame whose
                       ratio differs from the image's crops one of them
                       away — scaledToFill crops from the centre. Letting
                       the image set its own height removes the arithmetic
                       entirely, and keeps working if the banner is ever
                       redrawn at another ratio.

                       The card is taller than the picture because of the
                       inset below: the border needs somewhere to sit. */
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 13))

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
                    .frame(maxWidth: .infinity)
                }
                .padding(7)
                .padding(.bottom, 2)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 18))
                /* The app's own green rather than the usual grey hairline:
                   it ties a card from another product back to this one. */
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Brand.green, lineWidth: 1.5)
                )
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
