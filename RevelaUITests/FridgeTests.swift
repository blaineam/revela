import XCTest

/// The fridge: twelve stocks, the back of each box, and the load ritual.
final class FridgeTests: RevelaUITestCase {
    static let stocks = ["chrome25", "panchro400", "instantsun", "chrome64", "sungold200",
                         "drugstore400", "flash99", "portrait400", "velvet50",
                         "tungsten500t", "silver3200", "motion8"]

    func test_doorTap_opens_showsAll12Stocks_chrome64Detail_ISO64_SLIDE_1978() {
        launchStudio(fixture: "empty")
        openFridge()
        for id in Self.stocks {
            waitForHittable(el("fridge.stock.\(id)"))   // on the shelves, once the door has swung
        }
        el("fridge.stock.chrome64").tap()
        waitForLabel(el("stock.name"), "Chrome 64")
        XCTAssertEqual(el("stock.tag.year").label, "1978")
        XCTAssertEqual(el("stock.tag.iso").label, "ISO 64")
        XCTAssertEqual(el("stock.tag.kind").label, "SLIDE")
        XCTAssertTrue(app.segmentedControls["stock.mode"].buttons["Photos"].isSelected,
                      "a still stock loads for photos")
        XCTAssertTrue(app.segmentedControls["stock.exposures"].buttons["24"].isSelected)
        XCTAssertTrue(app.segmentedControls["stock.sound"].exists)
        XCTAssertEqual(button("stock.load").label, "Tear the foil · load the camera")
        XCTAssertFalse(el("stock.occupied").exists)

        // Honest off: no lab service to choose.
        let honest = app.switches["stock.honest"]
        waitForValue(honest, "1")
        XCTAssertTrue(app.segmentedControls["stock.service"].exists)
        honest.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitForValue(honest, "0")
        waitForGone(app.segmentedControls["stock.service"])
    }

    func test_cineStock_defaultsToReelMode_showsReelLength() {
        launchStudio(fixture: "empty")
        openStock("tungsten500t")
        waitForLabel(el("stock.tag.kind"), "CINE")
        let mode = app.segmentedControls["stock.mode"]
        waitFor(mode)
        waitUntil(mode.buttons["Motion reel"], "selected == true")
        XCTAssertTrue(app.segmentedControls["stock.reelLength"].buttons["1 min"].isSelected)
        XCTAssertFalse(app.segmentedControls["stock.exposures"].exists)
        // Back to photos: exposures return, reel length goes.
        mode.buttons["Photos"].tap()
        waitFor(app.segmentedControls["stock.exposures"])
        XCTAssertFalse(app.segmentedControls["stock.reelLength"].exists)
    }

    func test_loadRoll_12exp_ritual_landsOnCamera() {
        // Slow, so the first caption is still there when a busy Mac gets round to reading it.
        launchStudio(fixture: "empty", ["-UITestTimeScale", "4"])
        openStock("drugstore400")
        app.segmentedControls["stock.exposures"].buttons["12"].tap()
        button("stock.load").tap()
        waitForLabelContaining(el("ritual.load.caption"), "Drugstore 400")
        XCTAssertTrue(el("camera.root").waitForExistence(timeout: 90), "the ritual ends at the camera")
        waitForLabel(el("camera.counter"), "01")
        XCTAssertEqual(el("camera.counterTotal").label, "of 12")
        XCTAssertEqual(el("camera.stock").label, "DRUGSTORE 400")
        XCTAssertEqual(el("camera.mode").label, "HONEST ROLL")
        XCTAssertEqual(el("camera.status").label, "READY")
    }

    func test_occupiedCamera_showsCovenant_noLoadButton() {
        launch(fixture: "loaded")
        openStudioFromCamera()
        openStock("chrome25")
        let covenant = el("stock.occupied")
        waitFor(covenant)
        XCTAssertTrue(covenant.label.contains("The camera already has a roll in it."))
        XCTAssertFalse(button("stock.load").exists)
        XCTAssertFalse(app.segmentedControls["stock.mode"].exists)
    }

    func test_unshotRoll_offersSwap_andSwaps() {
        launch(fixture: "loaded", ["-UITestFrames", "0"])
        openStudioFromCamera()
        openStock("velvet50")
        waitFor(el("stock.swapNote"))
        let load = button("stock.load")
        XCTAssertEqual(load.label, "Swap it in · load the camera")
        load.tap()
        // The sheet goes; the camera now holds the new stock.
        waitForLabel(el("camera.stock"), "VELVET 50")
        waitForLabel(el("camera.counter"), "01")
    }

    private func openStudioFromCamera() {
        let studio = button("camera.studio")
        waitForHittable(studio)
        studio.tap()
        waitFor(button("studio.cameraButton"))
        waitUntilOnScreen(el("studio.fridgeEnd"))
    }
}
