import MillerSuite
import Observation
import SwiftUI

/// The film counter: everything Revela sells, on one screen, and the plans
/// that include it. The screen itself is the one all my apps share
/// (`SuiteShowcaseView`); the pictures, words and prices are Revela's.
struct RevelaPlansView: View {
    /// What the person reached for; it's the one selected.
    var focus: RevelaOffer = .everything

    private let gate = RevelaGate.shared
    private let shop = RevelaShop.shared
    /// Redraws when a roll comes home while the screen is up.
    @ObservedObject private var ledger = Ledger.shared

    var body: some View {
        SuiteShowcaseView(store: RevelaShowcaseStore.shared, content: content,
                          style: Self.style, focus: focus.productID)
            .preferredColorScheme(.dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("plans.root")
    }

    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://wemiller.com/privacy/")!

    /// The darkroom's red light and paper, in the app's own type.
    static let theme = SuiteTheme(background: ["#0A0406", "#16080B"], surface: "#1F0E11", surfaceStroke: "#38282B",
                                  accent: ["#FF4A2E", "#D31F3C"], textPrimary: "#FFF6F1", textSecondary: "#CFB6B0",
                                  onAccent: "#FFFFFF")
    static let style = SuiteShowcaseStyle(always: .dark, theme, titleFontName: "AmericanTypewriter-Bold")

    // MARK: - What it says

    private var content: SuiteShowcaseContent {
        SuiteShowcaseContent(
            appName: "Revela",
            headline: String(localized: "Twelve films.\nOne tiny darkroom."),
            subheadline: hasEverything
                ? String(localized: "Everything in Revela is yours, now and later. Thank you.")
                : String(localized: "Load a stock with a story, and watch your own photos come up in the tray."),
            hero: AnyViewBox(RevelaHeroArt()),
            sections: [moods, films, darkroom, lab],
            featured: [RevelaProducts.everything, RevelaProducts.darkroom, RevelaProducts.instant],
            preselected: RevelaProducts.everything,
            bundlesTitle: String(localized: "Or unlock everything I make"),
            bundles: SuiteBundles.all,
            freeNote: String(localized: "Free for everyone: the camera and one film stock you choose."),
            freePick: freePick,
            supportNote: String(localized: "Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the app keeps working either way."),
            termsURL: Self.termsURL, privacyURL: Self.privacyURL)
    }

    private var hasEverything: Bool { gate.hasAnswer && gate.access.hasEverything }

    private func owns(_ stock: FilmStock) -> Bool { gate.hasAnswer && gate.access.ownsFilm(stock.id) }

    private var moods: SuiteShowcaseContent.Section {
        .card(.init(title: String(localized: "One photo, twelve moods"),
                    detail: String(localized: "Every stock has its own color, grain and glow."),
                    artHeight: 236, art: AnyViewBox(FilmMoodsArt())))
    }

    private var films: SuiteShowcaseContent.Section {
        let detail: String
        if let price = shop.price(RevelaProducts.films[0]) {
            detail = gate.hasAnswer && gate.access.needsFilmChoice
                ? String(localized: "Your first one is free. Each of the others is \(price).")
                : String(localized: "Each one is \(price), and yours for good.")
        } else {
            detail = String(localized: "Yours for good, for as many rolls as you shoot.")
        }
        return .shelf(title: String(localized: "Film stocks"), detail: detail,
                      packs: FilmStock.catalog.map { stock in
                          .init(productID: RevelaProducts.film(stock.id), title: stock.name, included: owns(stock),
                                art: AnyViewBox(FilmRollArt(stock: stock)))
                      })
    }

    private var darkroom: SuiteShowcaseContent.Section {
        let detail = gate.hasAnswer && gate.darkroomOpen
            ? String(localized: "Bring in any photo you’ve ever taken. Rock the tray under the red light and watch it come up on your film.")
            : String(localized: "It opens by itself after \(RevelaAccess.rollsToOpenDarkroom) developed rolls. You have \(gate.rollsHome). Or step in today.")
        return .card(.init(title: String(localized: "Your own darkroom"), detail: detail,
                           prices: [.init(RevelaProducts.darkroom)], artHeight: 206, art: AnyViewBox(DarkroomTrayArt())))
    }

    private var lab: SuiteShowcaseContent.Section {
        .card(.init(title: String(localized: "A faster lab"),
                    detail: String(localized: "Have every roll back in an hour, or see it the moment you finish it. Overnight is always free."),
                    prices: [.init(RevelaProducts.oneHour, label: String(localized: "One hour")),
                             .init(RevelaProducts.instant, label: String(localized: "Instant"))],
                    artHeight: 196, art: AnyViewBox(InstantDevelopingArt())))
    }

    /// The one free box can be picked here too, until it has been.
    private var freePick: SuiteShowcaseContent.FreePick? {
        guard gate.hasAnswer, gate.access.needsFilmChoice else { return nil }
        let open = FilmStock.catalog.filter { !owns($0) }
        return .init(productIDs: Set(open.map { RevelaProducts.film($0.id) }),
                     note: String(localized: "One film is free. Choose the one you like best."),
                     confirmation: String(localized: "It’s yours for good, as many rolls as you like. You choose once."),
                     button: { id in
                         let name = open.first { RevelaProducts.film($0.id) == id }?.name ?? ""
                         return String(localized: "Choose \(name), free")
                     },
                     claim: { id in
                         guard let stock = open.first(where: { RevelaProducts.film($0.id) == id }) else { return }
                         RevelaGate.shared.chooseFreeFilm(stock)
                         SoundEngine.shared.play(.boxOpen)
                     })
    }
}

/// The three plans that include Revela, each with the apps it covers. No icon
/// may show twice in a picture; `SuiteIconWall` sees to that.
enum SuiteBundles {
    static let games = ["zap", "parlor", "tilebreak", "tri-add", "pinline", "ridgeshot", "kern", "afterglow", "wise-flyer"]
    static let utilities = ["blip", "blade", "luma", "ari", "sami", "enter-space", "haven", "pano-owl", "embr",
                            "mi-speaks", "deepsi", "keystone", "sightquick", "tom", "monkr"]

    static var all: [SuiteShowcaseContent.Bundle] {
        [.init(tier: .playerWon, title: "Player Won", detail: String(localized: "Revela and every game."),
               art: AnyViewBox(wall(games, [Color(red: 1.0, green: 0.36, blue: 0.55), Color(red: 0.48, green: 0.17, blue: 0.88)]))),
         .init(tier: .suite, title: "Miller Suite", detail: String(localized: "Revela and every utility."),
               art: AnyViewBox(wall(utilities, [Color(red: 0.25, green: 0.42, blue: 1.0), Color(red: 0.06, green: 0.64, blue: 0.78)]))),
         .init(tier: .ultimate, title: "Ultimate", detail: String(localized: "Every app and every game."),
               art: AnyViewBox(wall(mixed, [Color(red: 1.0, green: 0.36, blue: 0.24), Color(red: 0.63, green: 0.17, blue: 0.88)])))]
    }

    /// Utilities and games by turns, so a small picture shows both.
    private static var mixed: [String] {
        (0..<max(games.count, utilities.count)).flatMap { i in
            [utilities, games].compactMap { $0.indices.contains(i) ? $0[i] : nil }
        }
    }

    static func icon(_ name: String) -> SuiteAppIcon { SuiteAppIcon(id: name, image: Image("suite-\(name)")) }

    @MainActor private static func wall(_ others: [String], _ colors: [Color]) -> SuiteIconWall {
        SuiteIconWall(own: icon("revela"), others: others.map(icon), colors: colors)
    }
}

/// What the shared screen may sell: Revela's own purchases through
/// `RevelaShop`, and the plans through the Miller Suite's own model.
@MainActor @Observable
final class RevelaShowcaseStore: SuiteShowcaseStore {
    static let shared = RevelaShowcaseStore()

    @ObservationIgnored private let shop = RevelaShop.shared
    @ObservationIgnored private let gate = RevelaGate.shared
    @ObservationIgnored private let membership = SuiteMembership.shared
    @ObservationIgnored private let plans = SuiteModelShowcaseStore(model: SuiteMembership.shared.paywall) { id, _ in
        SuiteMembership.shared.includes(planID: id)
    }

    /// Nothing until it's known what this person has, so nobody is offered
    /// what they already paid for.
    var offers: [SuiteShowcaseOffer] {
        guard gate.hasAnswer else { return [] }
        return own + plans.offers.map { plan in
            // The package lists Player Won as Revela's own plan; its id says which it is.
            var plan = plan
            plan.bundle = plan.bundle ?? SuiteProductID.parse(plan.id)?.tier
            return plan
        }
    }

    private var own: [SuiteShowcaseOffer] {
        let access = gate.access
        let extras = [
            offer(RevelaProducts.everything, String(localized: "Everything"), String(localized: "Now and later"),
                  owned: access.hasEverything,
                  terms: String(localized: "One payment, no subscription. Films added later are included.")),
            offer(RevelaProducts.darkroom, String(localized: "Darkroom"), String(localized: "Open it today"),
                  owned: gate.darkroomOpen),
            offer(RevelaProducts.instant, String(localized: "Instant"), String(localized: "Skip the wait"),
                  owned: access.developsInstantly),
            offer(RevelaProducts.oneHour, String(localized: "One-hour lab"), String(localized: "On every roll"),
                  owned: access.developsInOneHour)
        ]
        let films = FilmStock.catalog.map { stock in
            offer(RevelaProducts.film(stock.id), stock.name, String(localized: "Yours for good"),
                  owned: access.ownsFilm(stock.id))
        }
        return (extras + films).compactMap { $0 }
    }

    private func offer(_ id: String, _ name: String, _ detail: String, owned: Bool,
                       terms: String? = nil) -> SuiteShowcaseOffer? {
        guard let product = shop.products[id] else { return nil }
        return SuiteShowcaseOffer(id: id, name: name, detail: detail, displayPrice: product.displayPrice,
                                  price: product.price, term: .once, owned: owned, terms: terms)
    }

    var busy: Bool { shop.busy || plans.busy }
    var message: String? { shop.message ?? plans.message }

    func load() async {
        shop.clearMessage()
        // Prices don't wait for iCloud to say what is owned, or the other way round.
        let owned = Task { await shop.refresh() }
        let listed = Task { await membership.loadPlans() }
        await shop.load()
        await listed.value
        await owned.value
    }

    func buy(_ id: String) async -> SuiteShowcaseOutcome {
        if SuiteProductID.parse(id) != nil { return await plans.buy(id) }
        if await shop.buy(id) { return .bought }
        return shop.message == nil ? .cancelled : .failed
    }

    /// One App Store sync; it reads the plans again as well.
    func restore() async { await shop.restore() }
}
