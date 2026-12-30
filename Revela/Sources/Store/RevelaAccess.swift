import Foundation

// What is free, what is sold, and who has what. No StoreKit and no UI here,
// so every rule can be tested on its own. `RevelaShop` finds out what was
// bought; `RevelaGate` holds the answer for the app.
//
// Free: the camera with ONE film stock, chosen once and kept for good, the
// overnight and send-away lab, reels, the shelf, the projector.
// Sold, each a single payment:
//   every other film stock · the darkroom straight away (it opens by itself
//   after `rollsToOpenDarkroom` rolls) · one-hour developing · instant
//   developing · everything, now and later.

/// The App Store product ids. Prices live in App Store Connect only.
enum RevelaProducts {
    static let prefix = "com.blaineam.revela"

    /// Everything on this list and everything added to it later.
    static let everything = "\(prefix).everything"
    /// The darkroom at the end of the hall, without the wait.
    static let darkroom = "\(prefix).darkroom"
    /// Turning "Honest roll" off: prints as soon as the roll is finished.
    static let instant = "\(prefix).develop.instant"
    /// The one-hour lab (`LabService.rush`).
    static let oneHour = "\(prefix).develop.onehour"

    static func film(_ stockID: String) -> String { "\(prefix).film.\(stockID)" }
    static var films: [String] { FilmStock.catalog.map { film($0.id) } }

    /// Every one-time purchase, in the order they're sold.
    static var all: [String] { [everything] + films + [darkroom, instant, oneHour] }
}

/// What one person may use.
struct RevelaAccess: Equatable, Codable, Sendable {
    /// Rolls that have to come home before the darkroom opens by itself.
    static let rollsToOpenDarkroom = 10

    /// An earlier buyer, or a Miller Suite, Player Won or Ultimate plan.
    var coversEverything = false
    /// One-time purchases made in Revela.
    var purchases: Set<String> = []
    /// The one stock that costs nothing. Nil until it's been chosen.
    var freeStockID: String?

    static let everything = RevelaAccess(coversEverything: true)

    var hasEverything: Bool { coversEverything || purchases.contains(RevelaProducts.everything) }

    func has(_ productID: String) -> Bool { hasEverything || purchases.contains(productID) }

    // MARK: Film

    func ownsFilm(_ stockID: String) -> Bool {
        has(RevelaProducts.film(stockID)) || freeStockID == stockID
    }

    /// The free box is still on offer. Someone who already has everything
    /// never sees the question.
    var needsFilmChoice: Bool {
        !hasEverything && freeStockID == nil && !purchases.isSuperset(of: RevelaProducts.films)
    }

    // MARK: The lab's speed

    /// "Honest roll" may be turned off.
    var developsInstantly: Bool { has(RevelaProducts.instant) }

    /// Whoever may skip the wait altogether may also wait an hour.
    var developsInOneHour: Bool { has(RevelaProducts.oneHour) || developsInstantly }

    func allows(_ service: LabService) -> Bool { service != .rush || developsInOneHour }

    /// The service a new roll starts on.
    var defaultService: LabService { developsInOneHour ? .rush : .overnight }

    /// The nearest load this person may make: an honest roll instead of a
    /// casual one, overnight instead of the one-hour lab.
    func settle(honest: Bool, service: LabService) -> (honest: Bool, service: LabService) {
        let honest = honest || !developsInstantly
        return (honest, honest && !allows(service) ? .overnight : service)
    }

    // MARK: The darkroom

    /// Open once it's bought, once enough rolls have come home, or if it
    /// was found before Revela had anything to sell.
    func darkroomOpen(rollsHome: Int, foundBefore: Bool) -> Bool {
        has(RevelaProducts.darkroom) || foundBefore || rollsHome >= Self.rollsToOpenDarkroom
    }

    static func rollsLeft(rollsHome: Int) -> Int { max(0, rollsToOpenDarkroom - rollsHome) }
}
