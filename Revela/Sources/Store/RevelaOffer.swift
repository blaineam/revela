import MillerSuite
import SwiftUI

/// Why a selling screen is on: what the person reached for.
enum RevelaOffer: Identifiable, Equatable {
    /// The free box hasn't been picked yet; the stock they touched, if any.
    case freeFilm(String?)
    case everything
    case film(String)
    case darkroom
    case oneHour
    case instant

    var id: String {
        switch self {
        case .freeFilm(let stock): return "free.\(stock ?? "")"
        case .everything: return "everything"
        case .film(let stock): return "film.\(stock)"
        case .darkroom: return "darkroom"
        case .oneHour: return "onehour"
        case .instant: return "instant"
        }
    }
}

extension RevelaGate {
    /// What to show someone who reached for a film they don't have.
    func offer(for stock: FilmStock) -> RevelaOffer {
        access.needsFilmChoice ? .freeFilm(stock.id) : .film(stock.id)
    }
}

/// Opens the right screen for an offer.
struct RevelaOfferSheet: View {
    let offer: RevelaOffer

    var body: some View {
        if case .freeFilm(let stockID) = offer {
            FilmChoiceView(initial: stockID.map(FilmStock.stock(for:)))
        } else {
            RevelaPlansView(focus: offer)
        }
    }
}

/// The colors of everything that sells: the darkroom's red light and paper.
enum ShopTheme {
    static let room = Color(red: 0.07, green: 0.03, blue: 0.03)
    static let glow = Color(red: 0.92, green: 0.20, blue: 0.12)
    static let light = Color(red: 0.98, green: 0.55, blue: 0.46)
    static let quiet = Color(red: 0.80, green: 0.68, blue: 0.64)
    static let card = Color(red: 0.15, green: 0.075, blue: 0.068)
    static let edge = Color.white.opacity(0.10)
}

/// The big red button, one per card.
struct ShopButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(prominent ? .white : ShopTheme.light)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 14)
            .background {
                if prominent {
                    Capsule().fill(LinearGradient(colors: [Color(red: 0.93, green: 0.29, blue: 0.19),
                                                           Color(red: 0.76, green: 0.17, blue: 0.13)],
                                                  startPoint: .top, endPoint: .bottom))
                } else {
                    Capsule().strokeBorder(ShopTheme.light.opacity(0.55), lineWidth: 1.5)
                }
            }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Buys one product: its price from the App Store, a spinner while it's
/// under way, and a check once it's theirs.
struct BuyButton: View {
    let productID: String
    let title: LocalizedStringKey
    /// What it says once owned.
    var owned: LocalizedStringKey = "Yours"
    var prominent = true

    private let shop = RevelaShop.shared
    private let gate = RevelaGate.shared

    init(_ title: LocalizedStringKey, productID: String, owned: LocalizedStringKey = "Yours",
         prominent: Bool = true) {
        self.title = title
        self.productID = productID
        self.owned = owned
        self.prominent = prominent
    }

    var body: some View {
        if gate.access.has(productID) {
            Label(owned, systemImage: "checkmark.seal.fill")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(ShopTheme.light)
                .frame(maxWidth: .infinity, minHeight: 50)
                .accessibilityIdentifier("shop.owned.\(productID)")
        } else {
            Button {
                Task { await shop.buy(productID) }
            } label: {
                if shop.buying == productID {
                    ProgressView().tint(.white)
                } else {
                    HStack(spacing: 8) {
                        Text(title)
                        if let price = shop.price(productID) {
                            Text(verbatim: "·").opacity(0.6)
                            Text(verbatim: price).monospacedDigit()
                        }
                    }
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                }
            }
            .buttonStyle(ShopButtonStyle(prominent: prominent))
            .disabled(shop.busy)
            .accessibilityIdentifier("shop.buy.\(productID)")
        }
    }
}

/// Whatever the App Store last had to say.
struct ShopMessage: View {
    private let shop = RevelaShop.shared

    var body: some View {
        if let message = shop.message {
            Text(verbatim: message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(10)
                .background(ShopTheme.card, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier("shop.message")
        }
    }
}

/// Shows the film counter by itself, once, after the first envelope has been
/// opened and the prints put away, and then rarely (`SuiteOfferPolicy` has the
/// rules). Never to anyone who bought something.
@MainActor
enum PlansOffer {
    static let center = makeCenter()

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: RevelaProducts.prefix, rules: .utility),
            productIDs: [RevelaProducts.everything],
            ownership: {
                await RevelaShop.shared.refresh()
                guard RevelaGate.shared.hasAnswer else { return .unknown }
                return await .check(alreadyPaid: RevelaGate.shared.access.hasEverything)
            })
        #if DEBUG
        center.isEnabled = !UITestMode.isOn && ScreenshotStage.route == nil
        #endif
        return center
    }
}
