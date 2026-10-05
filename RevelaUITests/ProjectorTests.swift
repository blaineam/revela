import XCTest

/// Projector night, from the photo stack.
final class ProjectorTests: RevelaUITestCase {
    private func tapScreen(_ x: CGFloat) {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.35)).tap()
    }

    func test_fromStack_counter1ofN_tapHalvesStep_pauseToggle_tvHelp_closeReturnsToStack() {
        launch(fixture: "demo", route: "stack")
        waitForLabel(el("stack.stock"), "SUNGOLD 200")
        button("stack.projector").tap()
        waitFor(el("projector.root"))
        waitForLabel(el("projector.counter"), "1 / 7")

        // Right half forward, left half back, wrapping round the carousel.
        tapScreen(0.85)
        waitForLabel(el("projector.counter"), "2 / 7")
        tapScreen(0.85)
        waitForLabel(el("projector.counter"), "3 / 7")
        tapScreen(0.15)
        waitForLabel(el("projector.counter"), "2 / 7")
        tapScreen(0.15)
        waitForLabel(el("projector.counter"), "1 / 7")
        tapScreen(0.15)
        waitForLabel(el("projector.counter"), "7 / 7")

        let auto = button("projector.autoAdvance")
        waitForValue(auto, "on")
        auto.tap()
        waitForValue(auto, "off")
        auto.tap()
        waitForValue(auto, "on")

        button("projector.tv").tap()
        waitForLabel(el("projector.mirrorHelp"), "PUT THE SHOW ON THE TV")
        XCTAssertTrue(app.staticTexts["Tap Screen Mirroring"].exists)
        button("projector.mirrorHelp.close").tap()
        waitForGone(el("projector.mirrorHelp"))
        XCTAssertTrue(button("projector.library").exists)

        button("projector.close").tap()
        waitForGone(el("projector.root"))
        waitForLabel(el("stack.counter"), "1 / 7")
    }
}
