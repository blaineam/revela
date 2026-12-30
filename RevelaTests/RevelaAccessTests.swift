import MillerSuite
import UIKit
import XCTest
@testable import Revela

/// What is free, what is sold, and who has what.
final class RevelaAccessTests: XCTestCase {
    private let chrome = "chrome25", velvet = "velvet50"

    func test_aNewPersonPicksOneFilm_andOwnsOnlyThat() {
        var access = RevelaAccess()
        XCTAssertTrue(access.needsFilmChoice)
        XCTAssertTrue(FilmStock.catalog.allSatisfy { !access.ownsFilm($0.id) })
        access.freeStockID = velvet
        XCTAssertFalse(access.needsFilmChoice)
        XCTAssertEqual(FilmStock.catalog.filter { access.ownsFilm($0.id) }.map(\.id), [velvet])
        XCTAssertFalse(access.developsInstantly)
        XCTAssertFalse(access.developsInOneHour)
        XCTAssertFalse(access.darkroomOpen(rollsHome: 0, foundBefore: false))
    }

    func test_aFilmOpensThatFilmAndNothingElse() {
        let access = RevelaAccess(purchases: [RevelaProducts.film(chrome)], freeStockID: velvet)
        XCTAssertEqual(Set(FilmStock.catalog.filter { access.ownsFilm($0.id) }.map(\.id)), [chrome, velvet])
        XCTAssertFalse(access.hasEverything)
        XCTAssertFalse(access.allows(.rush))
    }

    func test_buyingAFilmFirst_leavesTheFreeChoiceOpen_untilNoneAreLeft() {
        var access = RevelaAccess()
        access.purchases = [RevelaProducts.film("chrome25")]
        XCTAssertTrue(access.needsFilmChoice)
        XCTAssertTrue(access.ownsFilm("chrome25"))
        XCTAssertFalse(access.ownsFilm("velvet50"))
        access.purchases = Set(RevelaProducts.films)
        XCTAssertFalse(access.needsFilmChoice, "there's nothing left to choose")
    }

    func test_theBundleOpensEverything_alsoWhatIsAddedLater() {
        for access in [RevelaAccess(purchases: [RevelaProducts.everything]), .everything] {
            XCTAssertTrue(access.hasEverything)
            XCTAssertFalse(access.needsFilmChoice, "nobody who has every film is asked to pick one")
            XCTAssertTrue(RevelaProducts.all.allSatisfy(access.has))
            XCTAssertTrue(access.ownsFilm("a-stock-from-next-year"))
            XCTAssertTrue(access.darkroomOpen(rollsHome: 0, foundBefore: false))
            XCTAssertTrue(access.developsInstantly && access.developsInOneHour)
            XCTAssertEqual(access.defaultService, .rush)
        }
    }

    func test_theLabRunsAtTheSpeedThatWasBought() {
        let free = RevelaAccess(freeStockID: chrome)
        XCTAssertEqual(free.defaultService, .overnight)
        XCTAssertTrue(free.allows(.overnight) && free.allows(.sendAway))
        var lab = free.settle(honest: false, service: .rush)
        XCTAssertTrue(lab.honest)
        XCTAssertEqual(lab.service, .overnight)
        lab = free.settle(honest: true, service: .sendAway)
        XCTAssertEqual(lab.service, .sendAway, "a slower lab is left alone")

        let hour = RevelaAccess(purchases: [RevelaProducts.oneHour], freeStockID: chrome)
        lab = hour.settle(honest: false, service: .rush)
        XCTAssertTrue(lab.honest, "one hour isn't instant")
        XCTAssertEqual(lab.service, .rush)

        let instant = RevelaAccess(purchases: [RevelaProducts.instant], freeStockID: chrome)
        lab = instant.settle(honest: false, service: .rush)
        XCTAssertFalse(lab.honest)
        XCTAssertTrue(instant.allows(.rush), "instant brings the one-hour lab with it")
    }

    func test_theDarkroomOpensByItself_orAtOnce() {
        let free = RevelaAccess(freeStockID: chrome)
        let needed = RevelaAccess.rollsToOpenDarkroom
        XCTAssertFalse(free.darkroomOpen(rollsHome: needed - 1, foundBefore: false))
        XCTAssertTrue(free.darkroomOpen(rollsHome: needed, foundBefore: false))
        XCTAssertTrue(free.darkroomOpen(rollsHome: 0, foundBefore: true))
        XCTAssertTrue(RevelaAccess(purchases: [RevelaProducts.darkroom]).darkroomOpen(rollsHome: 0, foundBefore: false))
        XCTAssertEqual(RevelaAccess.rollsLeft(rollsHome: needed + 5), 0)
        XCTAssertEqual(RevelaAccess.rollsLeft(rollsHome: 3), needed - 3)
    }

    func test_productIDs_areDistinct_andNeverMistakenForAPlan() {
        XCTAssertEqual(RevelaProducts.all.count, FilmStock.catalog.count + 4)
        XCTAssertEqual(Set(RevelaProducts.all).count, RevelaProducts.all.count)
        for id in RevelaProducts.all {
            XCTAssertNil(SuiteProductID.parse(id), id)
            XCTAssertTrue(id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }, id)
        }
    }

    // MARK: Earlier buyers

    @MainActor
    func test_everyoneWhoBoughtRevelaBeforeItWasFreeKeepsEverything() {
        let cutoff = RevelaShop.earlierBuyers
        func keeps(_ build: String?, bought: Date?, _ env: SuiteGrandfather.Environment = .production) -> Bool {
            SuiteGrandfather.isGrandfathered(originalAppVersion: build, originalPurchaseDate: bought,
                                             environment: env, cutoff: cutoff)
        }
        let later = Date(timeIntervalSince1970: 1_830_000_000)
        for build in ["1", "31", "32", "33", "39"] { XCTAssertTrue(keeps(build, bought: later), build) }
        XCTAssertTrue(keeps("1.1.4", bought: later), "the version form, as a Mac reports it")
        XCTAssertTrue(keeps(nil, bought: Date(timeIntervalSince1970: 1_780_000_000)), "the date is enough")
        XCTAssertFalse(keeps("40", bought: later))
        XCTAssertFalse(keeps("1.2.0", bought: later))
        XCTAssertFalse(keeps("1.0", bought: later, .sandbox), "a tester's made-up first version proves nothing")
    }

    @MainActor
    func test_thisBuildIsTheFirstFreeOne() throws {
        let build = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(Int(build)), try XCTUnwrap(RevelaShop.earlierBuyers.firstFreeBuild),
                                    "a free build numbered like a paid one would give everything away")
    }
}

// MARK: - The gate

@MainActor
final class RevelaGateTests: XCTestCase {
    private func makeGate(_ defaults: UserDefaults, _ ledger: Ledger? = nil,
                          launch: RevelaGate.Launch = .live) -> RevelaGate {
        RevelaGate(defaults: defaults, ledger: ledger ?? Ledger(loadingFromDisk: false), launch: launch)
    }

    private func freshDefaults() -> UserDefaults {
        let (defaults, suite) = Fixtures.defaults()
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return defaults
    }

    func test_nothingIsLockedBeforeTheAppStoreHasSpoken() {
        let gate = makeGate(freshDefaults())
        XCTAssertFalse(gate.hasAnswer)
        XCTAssertTrue(gate.access.hasEverything)
        XCTAssertFalse(gate.access.needsFilmChoice)
        gate.apply(purchases: [], coversEverything: false)
        XCTAssertTrue(gate.hasAnswer)
        XCTAssertTrue(gate.access.needsFilmChoice)
    }

    func test_theFreeFilmIsChosenOnce_andSurvivesARelaunchAndAPlan() {
        let defaults = freshDefaults()
        let gate = makeGate(defaults)
        gate.apply(purchases: [], coversEverything: false)
        let velvet = FilmStock.stock(for: "velvet50"), chrome = FilmStock.stock(for: "chrome25")
        XCTAssertFalse(gate.isForSale(chrome), "no price before the free one is picked")
        XCTAssertEqual(gate.offer(for: chrome), .freeFilm("chrome25"))
        gate.chooseFreeFilm(velvet)
        gate.chooseFreeFilm(chrome)
        XCTAssertEqual(gate.access.freeStockID, "velvet50", "the first choice stands")
        XCTAssertTrue(gate.isForSale(chrome))
        XCTAssertEqual(gate.offer(for: chrome), .film("chrome25"))

        let relaunched = makeGate(defaults)
        XCTAssertEqual(relaunched.access, gate.access)
        // A plan that starts and ends leaves the free film where it was.
        relaunched.apply(purchases: [], coversEverything: true)
        XCTAssertFalse(relaunched.isForSale(chrome))
        relaunched.apply(purchases: [], coversEverything: false)
        XCTAssertEqual(relaunched.access.freeStockID, "velvet50")
        XCTAssertTrue(relaunched.isForSale(chrome))
    }

    func test_purchasesHoldOffline_andARefundTakesThemBack() {
        let defaults = freshDefaults()
        makeGate(defaults).apply(purchases: [RevelaProducts.darkroom], coversEverything: false)
        let offline = makeGate(defaults)
        XCTAssertTrue(offline.darkroomOpen)
        offline.apply(purchases: [], coversEverything: false)
        XCTAssertFalse(offline.darkroomOpen)
    }

    func test_tenRollsOpenTheDarkroomForGood() {
        let defaults = freshDefaults()
        let ledger = Ledger(loadingFromDisk: false)
        let gate = makeGate(defaults, ledger)
        gate.apply(purchases: [], coversEverything: false)
        for _ in 0..<(RevelaAccess.rollsToOpenDarkroom - 1) {
            ledger.record(.rollDeveloped(.init(stockID: "chrome25", frames: 1, honest: true, shotToTheEnd: false,
                                               service: .overnight, isReel: false, carryDays: 0)))
        }
        gate.countRolls(onShelf: 2)
        XCTAssertFalse(gate.darkroomOpen)
        ledger.record(.rollDeveloped(.init(stockID: "chrome25", frames: 1, honest: true, shotToTheEnd: false,
                                           service: .overnight, isReel: false, carryDays: 0)))
        gate.countRolls(onShelf: 2)
        XCTAssertTrue(gate.darkroomOpen)
        XCTAssertTrue(makeGate(defaults).darkroomOpen, "with a new ledger too")
    }

    func test_aBoughtDarkroomIsNotMistakenForAnEarnedOne() {
        let defaults = freshDefaults()
        let gate = makeGate(defaults)
        gate.apply(purchases: [], coversEverything: true)
        gate.countRolls(onShelf: 1)
        XCTAssertTrue(gate.darkroomOpen)
        gate.apply(purchases: [], coversEverything: false)
        XCTAssertFalse(gate.darkroomOpen, "a lapsed plan closes what only the plan had opened")
    }
}

// MARK: - The camera and the darkroom door

@MainActor
final class RevelaLocksTests: XCTestCase {
    private func store(_ shelf: Shelf, _ access: RevelaAccess) -> RollStore {
        RollStore(directory: shelf.dir, ledger: shelf.ledger, defaults: shelf.defaults, access: { access })
    }

    func test_onlyFilmsTheyHaveGoInTheCamera() throws {
        let store = store(try Shelf(self), RevelaAccess(freeStockID: "velvet50"))
        store.loadRoll(stock: FilmStock.stock(for: "chrome25"), capacity: 12, honest: true, service: .overnight)
        XCTAssertNil(store.currentRoll)
        store.loadRoll(stock: FilmStock.stock(for: "velvet50"), capacity: 12, honest: false, service: .rush)
        let roll = try XCTUnwrap(store.currentRoll)
        XCTAssertTrue(roll.honest)
        XCTAssertEqual(roll.service, .overnight)
    }

    /// A refused film must not cost the roll that's already loaded.
    func test_aRefusedFilmLeavesTheUnshotRollAlone() throws {
        let store = store(try Shelf(self), RevelaAccess(freeStockID: "velvet50"))
        store.loadRoll(stock: FilmStock.stock(for: "velvet50"), capacity: 24, honest: true, service: .overnight)
        store.loadRoll(stock: FilmStock.stock(for: "chrome25"), capacity: 12, honest: true, service: .overnight)
        XCTAssertEqual(store.currentRoll?.stockID, "velvet50")
    }

    func test_autoReloadGoesByWhatTheyHaveNow() throws {
        let shelf = try Shelf(self)
        let before = store(shelf, .everything)
        before.loadRoll(stock: FilmStock.stock(for: "chrome25"), capacity: 12, honest: false, service: .rush)
        before.rewindEarly()
        shelf.defaults.set(true, forKey: "autoReloadEnabled")

        let without = store(shelf, RevelaAccess(freeStockID: "velvet50"))
        without.autoReloadIfWanted()
        XCTAssertNil(without.currentRoll, "that film isn't theirs any more")

        let slower = store(shelf, RevelaAccess(freeStockID: "chrome25"))
        slower.autoReloadIfWanted()
        let roll = try XCTUnwrap(slower.currentRoll)
        XCTAssertTrue(roll.honest)
        XCTAssertEqual(roll.service, .overnight)
    }

    /// A roll that was loaded while everything was open is finished as it was.
    func test_aRollAlreadyInTheCameraStaysTheirs() throws {
        let shelf = try Shelf(self)
        store(shelf, .everything).loadRoll(stock: FilmStock.stock(for: "chrome25"), capacity: 12,
                                           honest: true, service: .rush)
        let later = store(shelf, RevelaAccess(freeStockID: "velvet50"))
        XCTAssertNotNil(later.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false)))
        XCTAssertEqual(later.currentRoll?.stockID, "chrome25")
        XCTAssertEqual(later.currentRoll?.service, .rush)
    }

    func test_aLockedDarkroomKeepsWhatWasDroppedOff_untilItOpens() throws {
        let inbox = try Fixtures.tempDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: inbox) }
        try Data("negative".utf8).write(to: inbox.appendingPathComponent("1.jpg"))
        var unlocked = false
        let router = LabRouter(inboxURL: inbox, isUnlocked: { unlocked })

        router.drainSharedInbox()
        XCTAssertFalse(router.knockedWhileLocked, "coming to the front never sells anything")
        router.handle(url: DarkroomSlot.labURL)
        XCTAssertTrue(router.knockedWhileLocked)
        XCTAssertFalse(router.isOpen)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path).count, 1)

        // Closed without buying: still locked, still in the slot.
        router.knockedWhileLocked = false
        router.lockedOfferDidDismiss()
        XCTAssertFalse(router.isOpen)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path).count, 1)

        unlocked = true
        router.lockedOfferDidDismiss()
        XCTAssertTrue(router.isOpen)
        XCTAssertEqual(router.handedIn.count, 1)
    }

    /// The samples that sell a film are developed by the real pipeline.
    func test_everyFilmHasASample_andNoTwoLookTheSame() throws {
        let photo = try XCTUnwrap(UIImage(named: SampleScene.redwoods.rawValue))
        var seen = Set<Data>()
        for stock in FilmStock.catalog {
            let sample = try XCTUnwrap(FilmRenderer.shared.sample(of: photo, on: stock, maxDimension: 120), stock.id)
            XCTAssertEqual(max(sample.size.width, sample.size.height), 120, accuracy: 1)
            seen.insert(try XCTUnwrap(sample.pngData()))
        }
        XCTAssertEqual(seen.count, FilmStock.catalog.count)
        for scene in SampleScene.allCases { XCTAssertNotNil(UIImage(named: scene.rawValue), scene.rawValue) }
    }
    /// What the plans screen counts on: twelve films, as it says, colors that
    /// keep the house rule, and a picture for every app it shows, once each.
    @MainActor
    func test_thePlansScreenHasWhatItShows() {
        XCTAssertEqual(FilmStock.catalog.count, 12, "the plans screen says twelve films, in its title and on the first card")
        XCTAssertEqual(RevelaPlansView.theme.forbiddenColors, [])
        let shown = ["revela"] + SuiteBundles.games + SuiteBundles.utilities
        XCTAssertEqual(Set(shown).count, shown.count)
        for name in shown { XCTAssertNotNil(UIImage(named: "suite-\(name)"), name) }
    }

    func test_everyOfferOpensOnItsOwnPurchase() {
        XCTAssertEqual(RevelaOffer.film("velvet50").productID, RevelaProducts.film("velvet50"))
        XCTAssertEqual(RevelaOffer.darkroom.productID, RevelaProducts.darkroom)
        XCTAssertEqual(RevelaOffer.oneHour.productID, RevelaProducts.oneHour)
        XCTAssertEqual(RevelaOffer.instant.productID, RevelaProducts.instant)
        XCTAssertNil(RevelaOffer.everything.productID, "the bundle is what it opens on anyway")
        XCTAssertEqual(SuiteProductID.parse(RevelaOffer.plans.productID ?? "")?.tier, .suite)
    }
}
