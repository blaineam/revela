import XCTest

/// The owner's manual on top of the fridge, and the darkroom ledger.
final class ManualLedgerTests: RevelaUITestCase {
    private func openManual() {
        launchStudio()
        let manual = button("fridge.manual")
        waitForHittable(manual)
        manual.tap()
        waitFor(el("manual.root"))
    }

    private func scrollTo(_ element: XCUIElement) {
        waitFor(element)
        var tries = 0
        while !element.isHittable && tries < 8 {
            el("manual.root").swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) scrolled into view")
    }

    private func flip(_ id: String) {
        let toggle = app.switches[id]
        scrollTo(toggle)
        let before = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitUntil(toggle, "value != %@", [before ?? ""])
    }

    func test_manual_togglesFlip() {
        openManual()
        let auto = app.switches["manual.autoReload"]
        waitForValue(auto, "0")
        flip("manual.autoReload")
        XCTAssertEqual(auto.value as? String, "1")
        flip("manual.autoReload")
        let photos = app.switches["manual.saveToPhotos"]
        waitForValue(photos, "0")   // test mode never delivers to Photos
        flip("manual.saveToPhotos")
        XCTAssertEqual(photos.value as? String, "1")
        flip("manual.saveToPhotos")
        XCTAssertEqual(photos.value as? String, "0")
        flip("manual.dogs")
        flip("manual.cats")
        XCTAssertTrue(button("manual.restore").exists, "restore is offered (not tapped: Photos)")
    }

    func test_manual_showsSupportSections_ledgerLink_count_stampedAndPencilEntries() {
        openManual()
        XCTAssertTrue(app.staticTexts["OWNER'S MANUAL"].exists)
        for title in ["1 · LOADING", "2 · THE ARCHIVE", "3 · THE HOUSEHOLD", "7 · THE LEDGER",
                      "Write to the darkroom", "If Revela earned it", "8 · COLOPHON"] {
            XCTAssertTrue(app.staticTexts[title].exists, "\(title) section")
        }

        let link = button("manual.ledger")
        scrollTo(link)
        // "Open the darkroom ledger N/16"
        let match = link.label.range(of: #"(\d+)/16"#, options: .regularExpression)
        XCTAssertNotNil(match, link.label)
        let earned = link.label[match!].split(separator: "/")[0]
        XCTAssertGreaterThan(Int(earned) ?? 0, 0, "the demo ledger has entries filed")
        link.tap()
        waitFor(el("ledger.root"))
        waitForLabel(el("ledger.count"), "\(earned) of 16 entries filed")
        XCTAssertEqual(el("ledger.entry.first-light").value as? String, "stamped")
        XCTAssertEqual(el("ledger.entry.safelight").value as? String, "stamped")
        XCTAssertEqual(el("ledger.entry.cold-storage").value as? String, "pencil")
        XCTAssertEqual(el("ledger.entry.the-archive").value as? String, "pencil")
        button("ledger.close").tap()
        waitForGone(el("ledger.root"))
        XCTAssertTrue(el("manual.root").exists)
        button("manual.close").tap()
        waitForGone(el("manual.root"))
    }

    func test_routeLedger_emptyBook_allPencil() {
        launch(fixture: "empty", route: "ledger", ["-UITestPlan", "free"])
        waitForLabel(el("ledger.count"), "0 of 16 entries filed")
        XCTAssertEqual(el("ledger.entry.first-light").value as? String, "pencil")
    }
}
