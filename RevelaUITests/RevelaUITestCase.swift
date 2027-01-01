import XCTest

/// Base for every Revela UI test: launches a DEBUG build in `-UITestMode`
/// (an isolated throwaway shelf, no Photos/notifications/camera prompts,
/// choreography sped up) with a named fixture, and offers waits that poll
/// instead of sleeping.
class RevelaUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// Generous enough for a cold simulator; most waits finish far sooner.
    let timeout: TimeInterval = 20

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app?.terminate()
    }

    var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Launch with a fixture (see UITestMode.swift) and optional screenshot route.
    @discardableResult
    func launch(fixture: String = "demo", route: String? = nil,
                _ extra: [String] = []) -> XCUIApplication {
        app.launchArguments = ["-UITestMode", "-UITestFixture", fixture,
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let route { app.launchArguments += ["-RVRoute", route] }
        app.launchArguments += extra
        app.launch()
        return app
    }

    /// Right after launch the paged hall reports its frames one page off
    /// while it settles on the fridge page; taps aimed then miss. Wait for
    /// a page-paged element to report an on-screen frame.
    func waitUntilOnScreen(_ element: XCUIElement,
                           file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        let window = app.windows.firstMatch
        let predicate = NSPredicate { _, _ in
            let f = element.frame, w = window.frame
            return !f.isEmpty && w.width > 300 && f.midX > w.minX && f.midX < w.maxX
        }
        let result = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: timeout)
        XCTAssertEqual(result, .completed, "\(element) never came on screen", file: file, line: line)
    }

    /// Flip a SwiftUI toggle by its own switch control. A tap at a point
    /// inside the row is sometimes dropped (iOS 27.2).
    func flipSwitch(_ toggle: XCUIElement,
                    file: StaticString = #filePath, line: UInt = #line) {
        let control = toggle.switches.firstMatch
        waitForHittable(control, file: file, line: line)
        control.tap()
    }

    /// Launch into the studio and wait for the fridge end to settle.
    @discardableResult
    func launchStudio(fixture: String = "demo", _ extra: [String] = []) -> XCUIApplication {
        launch(fixture: fixture, extra)
        waitUntilOnScreen(el("studio.fridgeEnd"))
        return app
    }

    // MARK: - Queries

    func el(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }

    // MARK: - Waits (no sleep)

    @discardableResult
    func waitFor(_ element: XCUIElement, _ message: String = "",
                 file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if element.exists { return element }
        XCTAssertTrue(element.waitForExistence(timeout: timeout),
                      "timed out waiting for \(element) \(message)", file: file, line: line)
        return element
    }

    func waitUntil(_ element: XCUIElement, _ format: String, _ args: [Any] = [],
                   timeout: TimeInterval? = nil,
                   file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: format, argumentArray: args)
        if predicate.evaluate(with: element) { return }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout ?? self.timeout)
        XCTAssertEqual(result, .completed,
                       "\(element) never satisfied \(format) \(args)", file: file, line: line)
    }

    func waitForLabel(_ element: XCUIElement, _ label: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        waitUntil(element, "label == %@", [label], file: file, line: line)
    }

    func waitForLabelContaining(_ element: XCUIElement, _ text: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        waitUntil(element, "label CONTAINS %@", [text], file: file, line: line)
    }

    func waitForValue(_ element: XCUIElement, _ value: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        waitUntil(element, "value == %@", [value], file: file, line: line)
    }

    func waitForGone(_ element: XCUIElement,
                     file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(element, "exists == false", file: file, line: line)
    }

    func waitForHittable(_ element: XCUIElement,
                         file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        waitUntil(element, "hittable == true", file: file, line: line)
    }

    // MARK: - Studio navigation

    /// The studio's floor: "fridge" or "shelf".
    var studioFloor: XCUIElement { el("studio.root") }

    func goToShelf() {
        retireStampCard()
        travel(by: "studio.hint.shelf", to: "shelf")
    }

    /// A newly filed ledger entry slides a card over the top of the studio
    /// (where the shelf hint is); tap it away like a person would. One roll can
    /// file several entries, and the next card takes the last one's place.
    func retireStampCard() {
        let card = el("ledgerStamp.card")
        for _ in 0..<6 {
            guard card.exists, card.isHittable else { return }
            let shown = card.label
            card.tap()
            waitUntil(card, "exists == false OR label != %@", [shown])
        }
        XCTAssertFalse(card.exists, "ledger cards kept coming")
    }

    func goToFridge() { travel(by: "studio.hint.fridge", to: "fridge") }

    /// Tap a floor hint until the studio has moved. The hint bobs and the
    /// floors spring, so a tap landing mid-spring can miss; one more tap
    /// once the hint is still is the honest fix, not a sleep.
    private func travel(by hintID: String, to floor: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let hint = button(hintID)
        for _ in 0..<3 {
            waitForHittable(hint, file: file, line: line)
            hint.tap()
            let moved = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", floor), object: studioFloor)
            if XCTWaiter().wait(for: [moved], timeout: 3) == .completed { return }
        }
        XCTFail("the studio never reached the \(floor)", file: file, line: line)
    }

    /// Tap the fridge door near its handle — never on a pinned magnet.
    func toggleFridgeDoor() {
        let door = el("fridge.door")
        waitForHittable(door)
        door.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    func openFridge() {
        toggleFridgeDoor()
        waitForValue(el("fridge.door"), "open")
    }

    /// Open the fridge and pick up a stock's box.
    func openStock(_ stockID: String) {
        openFridge()
        let box = el("fridge.stock.\(stockID)")
        waitForHittable(box)
        box.tap()
        waitFor(el("stock.name"))
    }

    /// A confirmation dialog's "keep it". iOS 27 shows the dialog as a
    /// popover-style sheet with no cancel button (iPhone and iPad alike):
    /// it goes away with a tap outside it. Older systems keep the button.
    func keepFromDialog(_ title: String = "Keep it") {
        let keep = app.buttons[title].firstMatch
        if keep.exists, keep.isHittable {
            keep.tap()
            return
        }
        let window = app.windows.firstMatch.frame
        let sheet = app.sheets.firstMatch.exists
            ? app.sheets.firstMatch.frame.insetBy(dx: -24, dy: -24) : .zero
        let candidates: [CGVector] = [CGVector(dx: 0.5, dy: 0.92), CGVector(dx: 0.5, dy: 0.12),
                                      CGVector(dx: 0.1, dy: 0.5), CGVector(dx: 0.9, dy: 0.5)]
        let spot = candidates.first { v in
            !sheet.contains(CGPoint(x: window.minX + window.width * v.dx,
                                    y: window.minY + window.height * v.dy))
        } ?? candidates[0]
        app.windows.firstMatch.coordinate(withNormalizedOffset: spot).tap()
    }

    func tapDialogButton(_ title: String) {
        let b = app.buttons[title].firstMatch
        waitFor(b)
        b.tap()
    }

    /// Drag a lever/handle from one normalized point of an element to another.
    /// The points come from the element's frame, read once and anchored on
    /// the app: the wind lever and the DEV tray leave the screen the moment a
    /// drag does its job, and an element-anchored gesture re-queries its
    /// element mid-flight and fails when it's gone.
    func drag(_ element: XCUIElement, from: CGVector, to: CGVector, hold: TimeInterval = 0.05) {
        let frame = element.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func point(_ v: CGVector) -> XCUICoordinate {
            origin.withOffset(CGVector(dx: frame.minX + frame.width * v.dx,
                                       dy: frame.minY + frame.height * v.dy))
        }
        point(from).press(forDuration: hold, thenDragTo: point(to))
    }

    /// Swipe the studio down onto the shelf (the shelf hangs above the fridge).
    func swipeStudioToShelf() {
        let root = el("studio.root")
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
            .press(forDuration: 0.05,
                   thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        waitForValue(root, "shelf")
    }

    /// The shelf slot for a stock.
    func shelfRoll(_ stockID: String) -> XCUIElement { el("shelf.roll.\(stockID)") }
}

extension RevelaUITestCase {
    /// Brings something on the plans screen to where a tap lands on it. The buy
    /// panel (its choices, then the button) lies over the bottom of the page on a
    /// phone; on a wide screen the choices have a column of their own.
    func scrollOnPlans(to element: XCUIElement) {
        waitFor(element)
        let buy = button("SuiteShowcaseBuy")
        waitFor(buy)
        for _ in 0..<24 {
            let page = el("SuiteShowcasePage").frame
            let f = element.frame
            let beside = buy.frame.minX >= page.maxX
            let choices = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'SuiteOffer.'"))
            let panelTop = choices.allElementsBoundByIndex.map(\.frame.minY).reduce(buy.frame.minY, min)
            let inSidebar = beside && f.midX > page.maxX
            let bottom = inSidebar ? buy.frame.minY - 20 : beside ? page.maxY - 40 : panelTop - 40
            let top = page.minY + 90
            let x = inSidebar ? buy.frame.minX + 4 : page.minX + 12
            let room = bottom - top - 20
            let distance: CGFloat
            if f.midY > bottom { distance = -min(f.midY - bottom + 60, room) }
            else if f.midY < top { distance = min(top - f.midY + 60, room) }
            else { break }
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: x, dy: distance < 0 ? bottom - 10 : top + 10))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.isHittable, "\(element) scrolled into view")
    }
}
