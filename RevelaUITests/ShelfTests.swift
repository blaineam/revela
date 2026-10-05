import XCTest

/// The shelf: boxes, sealed envelopes and parcels at the lab, the photo
/// stack inside a box, and tossing prints or whole boxes.
final class ShelfTests: RevelaUITestCase {
    private func launchShelf() {
        launch(fixture: "demo", route: "shelf")
        waitForValue(studioFloor, "shelf")
        waitForHittable(shelfRoll("sungold200"))
    }

    func test_shelfStates_parcelNotReady_tossBoxKeep_thenRevelaOnly() {
        launchShelf()
        waitForLabel(el("shelf.title"), "THE SHELF")
        XCTAssertEqual(shelfRoll("sungold200").value as? String, "box")
        XCTAssertEqual(shelfRoll("chrome64").value as? String, "envelope")
        XCTAssertEqual(shelfRoll("velvet50").value as? String, "atLab")
        XCTAssertTrue(el("shelf.radio").exists)
        XCTAssertFalse(el("shelf.empty").exists)
        waitForHittable(button("studio.hint.fridge"))

        // A roll still at the lab can't be opened.
        shelfRoll("velvet50").tap()
        XCTAssertFalse(el("envelope.root").waitForExistence(timeout: 1.5))
        XCTAssertEqual(shelfRoll("velvet50").value as? String, "atLab")

        // Toss the whole box: keep it first…
        shelfRoll("sungold200").press(forDuration: 1.0)
        tapDialogButton("Toss this box")
        waitFor(app.staticTexts["Toss the whole box?"])
        keepFromDialog()
        waitForGone(app.staticTexts["Toss the whole box?"])
        XCTAssertTrue(shelfRoll("sungold200").exists)
        // …then really toss it (from Revela only — never Photos in a test).
        shelfRoll("sungold200").press(forDuration: 1.0)
        tapDialogButton("Toss this box")
        tapDialogButton("Delete from Revela only")
        waitForGone(shelfRoll("sungold200"))
        XCTAssertTrue(shelfRoll("chrome64").exists, "only that box goes")
    }

    func test_openBox_SUNGOLD200_1of7_filmStrip_flick_rotate_tossKeepThenToss_boxUp() {
        launchShelf()
        shelfRoll("sungold200").tap()
        waitFor(el("stack.root"))
        waitForLabel(el("stack.stock"), "SUNGOLD 200")
        waitForLabel(el("stack.counter"), "1 / 7")
        // The box's last frame is a movie — on top, as a strip of film.
        waitForValue(el("stack.top"), "film")
        el("stack.top").swipeLeft()
        waitForLabel(el("stack.counter"), "2 / 7")
        waitForValue(el("stack.top"), "print")
        el("stack.top").swipeRight()
        waitForLabel(el("stack.counter"), "3 / 7")

        button("stack.rotate").tap()
        XCTAssertEqual(el("stack.counter").label, "3 / 7")

        button("stack.toss").tap()
        waitFor(app.staticTexts["Toss this print?"])
        keepFromDialog()
        waitForGone(app.staticTexts["Toss this print?"])
        XCTAssertEqual(el("stack.counter").label, "3 / 7")

        button("stack.toss").tap()
        tapDialogButton("Delete from Revela only")
        waitUntil(el("stack.counter"), "label ENDSWITH %@", [" / 6"])

        button("stack.boxUp").tap()
        waitForGone(el("stack.root"))
        waitForValue(shelfRoll("sungold200"), "box")
        waitForHittable(shelfRoll("sungold200"))
    }
}
