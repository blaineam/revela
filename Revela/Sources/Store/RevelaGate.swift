import Foundation
import Observation

/// The one place that answers "may this person do that?". The fridge, the
/// camera's auto-reload, the darkroom and the plans screen all ask here;
/// `RevelaShop` tells it what the App Store said.
@MainActor @Observable
final class RevelaGate {
    static let shared = RevelaGate()

    /// The last answer. Nil only on a first launch, until the App Store has
    /// spoken: nothing is locked and no price is shown before that, so
    /// nobody who paid ever sees a lock flash by after an update.
    private var answer: RevelaAccess?
    var access: RevelaAccess { answer ?? .everything }
    var hasAnswer: Bool { answer != nil }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let ledger: Ledger

    private static let accessKey = "revela.access"
    /// Set by the studio since 1.0, the day the darkroom first appeared.
    static let darkroomFoundKey = "labUnlockedOnce"

    /// Who this launch is. Real launches ask the App Store.
    enum Launch { case live, owner, free }
    static let launch: Launch = {
        #if DEBUG
        if UITestMode.isOn { return UITestMode.isFreePlan ? .free : .owner }
        // The screenshot rig has no App Store account behind it.
        if ScreenshotStage.isDemo || ScreenshotStage.route != nil { return .owner }
        #endif
        // The unit tests' host app never asks the App Store either.
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil ? .live : .owner
    }()

    init(defaults: UserDefaults = .standard, ledger: Ledger? = nil, launch: Launch? = nil) {
        self.defaults = defaults
        self.ledger = ledger ?? .shared
        let remembered = defaults.data(forKey: Self.accessKey)
            .flatMap { try? JSONDecoder().decode(RevelaAccess.self, from: $0) }
        switch launch ?? Self.launch {
        case .owner: answer = .everything
        case .free: answer = remembered ?? RevelaAccess()
        case .live: answer = remembered
        }
    }

    private func change(_ edit: (inout RevelaAccess) -> Void) {
        var next = answer ?? RevelaAccess()
        edit(&next)
        guard next != answer else { return }
        answer = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.accessKey) }
    }

    /// What the App Store and the Miller Suite said.
    func apply(purchases: Set<String>, coversEverything: Bool) {
        change {
            $0.purchases = purchases
            $0.coversEverything = coversEverything
        }
    }

    /// Keep one stock for good. The first choice stands.
    func chooseFreeFilm(_ stock: FilmStock) {
        guard access.needsFilmChoice else { return }
        change { $0.freeStockID = stock.id }
    }

    // MARK: Questions

    /// A film box that costs money. None do until the free one is chosen.
    func isForSale(_ stock: FilmStock) -> Bool {
        !access.needsFilmChoice && !access.ownsFilm(stock.id)
    }

    /// Rolls brought home over the camera's whole life. The ledger remembers
    /// boxes that were thrown away; the shelf knows the ones restored from Photos.
    var rollsHome: Int { max(rollsOnShelf, ledger.stats[.rollsDeveloped]) }
    private var rollsOnShelf = 0

    private var darkroomFoundBefore: Bool { defaults.bool(forKey: Self.darkroomFoundKey) }

    var darkroomOpen: Bool {
        access.darkroomOpen(rollsHome: rollsHome, foundBefore: darkroomFoundBefore)
    }

    /// Count what's on the shelf. Once enough rolls have opened the darkroom
    /// by themselves it stays open, whatever is bought or lapses.
    func countRolls(onShelf: Int) {
        if onShelf > rollsOnShelf { rollsOnShelf = onShelf }
        guard rollsHome >= RevelaAccess.rollsToOpenDarkroom, !darkroomFoundBefore else { return }
        defaults.set(true, forKey: Self.darkroomFoundKey)
    }
}
