import StoreKitTest
import XCTest

/// Revela as someone meets it who has just downloaded it: the free film, the
/// price tags, the locked darkroom, and buying. Products and purchases come
/// from Suite.storekit. Every screen is attached as a picture (`counter-…`).
final class FilmCounterTests: RevelaUITestCase {
    private var storeKit: SKTestSession!

    override func setUpWithError() throws {
        try super.setUpWithError()
        storeKit = try SKTestSession(configurationFileNamed: "Suite")
        storeKit.resetToDefaultState()
        storeKit.clearTransactions()
        storeKit.disableDialogs = true
    }

    override func tearDownWithError() throws {
        storeKit?.clearTransactions()
        try super.tearDownWithError()
    }

    private static let prefix = "com.blaineam.revela"

    private func launchFree(film: String? = "sungold200", rolls: Int = 0, _ extra: [String] = []) {
        var arguments = ["-UITestPlan", "free"] + extra
        if let film { arguments += ["-UITestFilm", film] }
        if rolls > 0 { arguments += ["-UITestRolls", "\(rolls)"] }
        launchStudio(fixture: "empty", arguments)
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "counter-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func buy(_ product: String) -> XCUIElement { button("shop.buy.\(Self.prefix).\(product)") }

    private func scrollTo(_ element: XCUIElement, in root: String) {
        waitFor(element)
        var tries = 0
        while !element.isHittable && tries < 14 {
            el(root).swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) scrolled into view")
    }

    /// The first box picked up asks which one is free; the choice leads
    /// straight to loading it, on the overnight lab.
    func test_pickingTheFreeFilm() {
        launchFree(film: nil)
        openFridge()
        waitFor(el("fridge.freeNote"))
        waitForHittable(el("fridge.stock.velvet50"))
        el("fridge.stock.velvet50").tap()
        waitForLabel(el("choice.name"), "Velvet 50")
        picture("free-film")
        // The boxes are a sideways shelf, centred on the one being looked at.
        let other = button("choice.stock.sungold200")
        var swipes = 0
        // (Asking an off-screen element whether it's hittable is itself a failure.)
        waitFor(other)
        while other.frame.minX < 0 && swipes < 6 {
            button("choice.stock.velvet50").swipeRight()
            swipes += 1
        }
        other.tap()
        waitForLabel(el("choice.name"), "Sungold 200")
        button("choice.choose").tap()
        tapDialogButton("Choose Sungold 200")
        waitForLabel(el("stock.name"), "Sungold 200")
        XCTAssertTrue(app.segmentedControls["stock.service"].buttons["Overnight"].isSelected)
        XCTAssertTrue(button("stock.load").exists)
    }

    func test_otherFilmsCarryAPrice_andBuyingOneLeadsToLoadingIt() {
        launchFree()
        openFridge()
        let box = el("fridge.stock.chrome25")
        waitForValue(box, "$1.99")
        XCTAssertEqual(el("fridge.stock.sungold200").value as? String ?? "", "")
        picture("fridge-prices")
        waitForHittable(box)
        box.tap()
        waitForLabel(el("sale.name"), "Chrome 25")
        waitForLabelContaining(buy("film.chrome25"), "$1.99")
        picture("film")
        buy("film.chrome25").tap()
        waitForLabel(el("stock.name"), "Chrome 25")
        waitForHittable(button("stock.load"))
    }

    /// The shared plans screen's one buy button, and what it's about to sell.
    private var buyNow: XCUIElement { button("SuiteShowcaseBuy") }

    private func buyWhatIsSelected(_ price: String) {
        waitFor(el("plans.root"))
        waitForLabelContaining(buyNow, price)
        waitForHittable(buyNow)
        buyNow.tap()
        waitForGone(el("plans.root"))
    }

    private func closePlans() {
        button("SuiteShowcaseClose").tap()
        waitForGone(el("plans.root"))
    }

    private func openCounter() {
        let manual = button("fridge.manual")
        waitForHittable(manual)
        manual.tap()
        scrollTo(button("manual.counter"), in: "manual.root")
        button("manual.counter").tap()
        waitFor(el("plans.root"))
    }

    private func closeManual() {
        button("manual.close").tap()
        waitForGone(el("manual.root"))
    }

    /// Turning "Honest roll" off or asking for the one-hour lab sells it, and
    /// closing the screen puts the switch back.
    func test_aFasterLabIsSoldWhereItIsAskedFor() {
        launchFree()
        openStock("sungold200")
        let honest = app.switches["stock.honest"]
        waitForValue(honest, "1")
        honest.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitFor(el("plans.root"))
        waitForLabelContaining(buyNow, "$2.99")
        picture("instant")
        closePlans()
        waitForValue(honest, "1")

        app.segmentedControls["stock.service"].buttons["Rush · 1 hour"].tap()
        waitFor(el("plans.root"))
        waitForLabelContaining(buyNow, "$0.99")
        picture("one-hour")
        buyWhatIsSelected("$0.99")
        XCTAssertTrue(app.segmentedControls["stock.service"].buttons["Rush · 1 hour"].isSelected, "what they bought stays picked")
    }

    func test_theDarkroomDoor_locked_thenBought() {
        launchFree(rolls: 3)
        let sign = button("studio.labSign")
        waitForValue(sign, "locked")
        waitForHittable(sign)
        sign.tap()
        waitUntilOnScreen(button("lab.locked.open"))
        waitForLabelContaining(el("lab.locked.left"), "7")
        picture("locked-darkroom")
        button("lab.locked.open").tap()
        waitFor(el("plans.root"))
        waitForLabelContaining(buyNow, "$3.99")
        picture("darkroom")
        buyWhatIsSelected("$3.99")
        waitFor(el("lab.door"))
    }

    func test_tenRollsOpenTheDarkroom() {
        launchFree(rolls: 10)
        waitForValue(button("studio.labSign"), "open")
    }

    func test_sharedPhotosWaitAtALockedDarkroom() {
        launchFree(["-UITestInbox", "2"])
        XCTAssertFalse(el("lab.root").exists)
        app.open(URL(string: "revela://lab")!)
        buyWhatIsSelected("$3.99")
        waitFor(el("lab.root"), "what they shared goes onto the bench")
        waitForLabel(el("lab.benchCount"), "2 negatives on the bench")
        picture("bench")
    }

    /// The whole screen, top to bottom, then the bundle.
    func test_thePlansScreen_andTheBundleOpensEverything() {
        launchFree()
        openCounter()
        waitForLabelContaining(buyNow, "$14.99")
        for (id, price) in [("everything", "$14.99"), ("darkroom", "$3.99"), ("develop.instant", "$2.99")] {
            waitForLabelContaining(button("SuiteOffer.\(Self.prefix).\(id)"), price)
        }
        picture("plans-1")
        for page in 2...6 {
            el("SuiteShowcasePage").swipeUp()
            picture("plans-\(page)")
        }
        XCTAssertTrue(button("SuiteShowcaseRestore").exists)
        XCTAssertTrue(el("SuiteSupportNote").exists)
        buyWhatIsSelected("$14.99")
        closeManual()
        openFridge()
        XCTAssertEqual(el("fridge.stock.chrome25").value as? String ?? "", "", "no price tags left")
        waitForValue(button("studio.labSign"), "open")
    }

    /// Restore says so when there's nothing, and brings back what was bought
    /// somewhere else.
    @MainActor
    func test_restore_saysWhenThereIsNothing_andBringsBackAPurchase() async throws {
        launchFree()
        let manual = button("fridge.manual")
        waitForHittable(manual)
        manual.tap()
        scrollTo(button("manual.counter"), in: "manual.root")
        button("manual.counter").tap()
        waitFor(el("plans.root"))
        waitForLabelContaining(buyNow, "$14.99")

        let restore = button("SuiteShowcaseRestore")
        waitForHittable(restore)
        restore.tap()
        waitFor(app.staticTexts["There was nothing to restore for this Apple Account."].firstMatch)

        try await storeKit.buyProduct(identifier: "\(Self.prefix).everything")
        waitFor(app.staticTexts["Everything in Revela is yours, now and later. Thank you."].firstMatch)
        waitForHittable(restore)
        restore.tap()
        waitFor(app.staticTexts["Your purchases are back."].firstMatch)
        picture("restored")
    }

    /// Every film has its place on the screen, and picking one sells that one.
    func test_everyFilmIsOnTheScreen_andOneCanBeBoughtThere() {
        launchFree()
        openCounter()
        waitForLabelContaining(buyNow, "$14.99")
        for film in ["chrome25", "panchro400", "instantsun", "chrome64", "sungold200", "drugstore400",
                     "flash99", "portrait400", "velvet50", "tungsten500t", "silver3200", "motion8"] {
            XCTAssertTrue(button("SuitePack.\(Self.prefix).film.\(film)").exists, film)
        }
        let first = button("SuitePack.\(Self.prefix).film.chrome25")
        scrollTo(first, in: "SuiteShowcasePage")
        first.tap()
        waitForLabelContaining(buyNow, "Chrome 25")
        picture("film-picked")
        buyWhatIsSelected("$1.99")
        closeManual()
        openStock("chrome25")
    }

    /// The free film can be picked on this screen as well.
    func test_theFreeFilmCanBePickedOnThePlansScreen() {
        launchFree(film: nil)
        openCounter()
        waitForLabelContaining(buyNow, "$14.99")
        let first = button("SuitePack.\(Self.prefix).film.chrome25")
        scrollTo(first, in: "SuiteShowcasePage")
        first.tap()
        let keep = button("SuiteShowcaseFreePick")
        waitForLabel(keep, "Choose Chrome 25, free")
        picture("free-pick")
        keep.tap()
        waitFor(button("SuiteShowcaseFreePickConfirm"))
        button("SuiteShowcaseFreePickConfirm").tap()
        waitForGone(keep)
        closePlans()
        closeManual()
        openFridge()
        XCTAssertFalse(el("fridge.freeNote").exists)
        XCTAssertEqual(el("fridge.stock.chrome25").value as? String ?? "", "")
    }

    /// Someone who has everything never sees a price.
    func test_anOwnerSeesNoPrices() {
        launchStudio(fixture: "empty")
        openFridge()
        XCTAssertFalse(el("fridge.freeNote").exists)
        waitForHittable(el("fridge.stock.chrome25"))
        el("fridge.stock.chrome25").tap()
        waitForLabel(el("stock.name"), "Chrome 25")
    }

    /// Buying before choosing: the bought box loads at once, and the free
    /// choice still stands open for another.
    func test_aFilmBoughtBeforeTheFreeChoice_isNotAskedAbout() {
        launchFree(film: nil)
        openCounter()
        waitForLabelContaining(buyNow, "$14.99")
        let first = button("SuitePack.\(Self.prefix).film.chrome25")
        scrollTo(first, in: "SuiteShowcasePage")
        first.tap()
        buyWhatIsSelected("$1.99")
        closeManual()
        openFridge()
        waitFor(el("fridge.freeNote"))
        waitForHittable(el("fridge.stock.chrome25"))
        el("fridge.stock.chrome25").tap()
        waitForLabel(el("stock.name"), "Chrome 25")
    }
}
