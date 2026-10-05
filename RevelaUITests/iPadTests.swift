import XCTest

/// iPad: every orientation is allowed, so the studio, shelf, lab and load
/// ritual must hold up in landscape.
final class iPadTests: RevelaUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        try super.tearDownWithError()
    }

    func test_landscape_studioShelfAndLab_reachable() {
        launchStudio()
        let window = app.windows.firstMatch
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "landscape")
        goToShelf()
        waitForHittable(shelfRoll("sungold200"))
        goToFridge()
        button("studio.labSign").tap()
        let door = el("lab.door")
        waitUntilOnScreen(door)
        door.tap()
        waitFor(el("lab.root"))
        button("lab.leave").tap()
        waitForGone(el("lab.root"))
    }

    func test_landscape_loadRitual_landsOnCamera() {
        launchStudio(fixture: "empty")
        openStock("portrait400")
        button("stock.load").tap()
        waitFor(el("camera.root"))
        waitForLabel(el("camera.stock"), "PORTRAIT 400")
        waitForLabel(el("camera.counterTotal"), "of 24")
    }
}
