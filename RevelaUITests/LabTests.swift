import XCTest

/// The darkroom: negatives on the bench, the developer tray, the scanner,
/// and the sealed envelope that lands on the shelf.
final class LabTests: RevelaUITestCase {
    func test_routeLab_3negatives_chooseStock_develop_agitate_scan_delivered_backToStudio_newEnvelopeOnShelf() {
        launch(fixture: "demo", route: "lab")
        waitFor(el("lab.root"))
        waitForLabel(el("lab.benchCount"), "3 negatives on the bench")
        waitForValue(el("lab.title"), "gather")
        let stock = button("lab.stock.panchro400")
        waitFor(stock)
        stock.tap()
        waitForValue(stock, "chosen")
        button("lab.develop").tap()
        waitForValue(el("lab.title"), "developing")
        XCTAssertTrue(el("lab.progress").label.hasSuffix("%"))
        // Agitate: sweep through the tray until the prints come up.
        let tray = el("lab.devTray")
        waitForHittable(tray)
        let sweeps: [(CGVector, CGVector)] = [
            (CGVector(dx: 0.05, dy: 0.1), CGVector(dx: 0.95, dy: 0.9)),
            (CGVector(dx: 0.95, dy: 0.1), CGVector(dx: 0.05, dy: 0.9)),
        ]
        // Keep agitating until the prints are fully up (progress reads the
        // smaller of agitation and the developer's own progress).
        for n in 0..<8 {
            // Snapshots, not element queries: developing can finish between
            // two queries and take the bar and the tray off screen with it.
            guard (el("lab.title").value as? String) == "developing",
                  let progress = try? el("lab.progress").snapshot(), progress.label != "100%",
                  let frame = (try? tray.snapshot())?.frame else { break }
            let (from, to) = sweeps[n % sweeps.count]
            let origin = app.coordinate(withNormalizedOffset: .zero)
            func point(_ v: CGVector) -> XCUICoordinate {
                origin.withOffset(CGVector(dx: frame.minX + frame.width * v.dx, dy: frame.minY + frame.height * v.dy))
            }
            point(from).press(forDuration: 0.05, thenDragTo: point(to))
        }
        // Scanning then delivery (the scanner runs fast in test mode).
        waitForValue(el("lab.title"), "delivered")
        XCTAssertTrue(app.staticTexts["Sealed and on the shelf. Go tear it open."].exists)
        button("lab.backToStudio").tap()
        waitForGone(el("lab.root"))
        waitUntilOnScreen(el("studio.fridgeEnd"))
        goToShelf()
        waitForValue(shelfRoll("panchro400"), "envelope")
    }

    func test_sharedInbox_2drops_opensLabOnLaunch_with2negatives() {
        launch(fixture: "empty", ["-UITestInbox", "2"])
        waitFor(el("lab.root"), "the night slot is emptied onto the bench")
        waitForLabel(el("lab.benchCount"), "2 negatives on the bench")
        XCTAssertTrue(el("lab.develop").exists)
        XCTAssertTrue(el("lab.bringIn").label.contains("Add more"))
    }

    func test_openURL_revelaLab_opensDarkroom() {
        launchStudio(fixture: "empty")
        XCTAssertFalse(el("studio.labSign").exists, "not unlocked — the URL is the way in")
        app.open(URL(string: "revela://lab")!)
        waitFor(el("lab.root"))
        waitForValue(el("lab.title"), "gather")
        waitForHittable(button("lab.leave"))   // the cover may still be settling
        button("lab.leave").tap()
        waitForGone(el("lab.root"))
    }
}
