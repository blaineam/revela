import XCTest

/// The studio: the fridge end of the hall, the shelf above it, and the lab
/// door down the hall once it's been earned.
final class StudioTests: RevelaUITestCase {
    func test_emptyStudio_showsClosedFridge_noShelfHint_darkLabSign() {
        launchStudio(fixture: "empty", ["-UITestPlan", "free"])
        waitForValue(studioFloor, "fridge")
        waitForValue(el("fridge.door"), "closed")
        XCTAssertTrue(el("fridge.calendarPad").exists)
        XCTAssertTrue(el("fridge.manual").exists)
        XCTAssertFalse(el("studio.hint.shelf").exists, "nothing on the shelf — no way up")
        waitForValue(button("studio.labSign"), "locked")   // earned, not given
        XCTAssertFalse(el("studio.cameraButton").exists, "no film loaded")
        XCTAssertFalse(el("fridge.magnet.0").exists, "no prints to pin yet")
        // The shelf exists above, empty, with its own way back down.
        let empty = el("shelf.empty")
        XCTAssertTrue(empty.exists)
        XCTAssertTrue(empty.label.contains("Nothing of yours up here yet"))
    }

    func test_demo_wallPrints_shelfByHintAndSwipe_labSignWalksToDoor_doorOpensLab_leaveReturns() {
        launchStudio()
        XCTAssertTrue(el("fridge.magnet.0").exists, "developed prints get pinned to the door")
        XCTAssertTrue(el("fridge.wallPhoto.0").exists, "and one hangs on the wall")

        // Up to the shelf by the hint, back down, and up again by the swipe.
        goToShelf()
        waitForLabel(el("shelf.title"), "THE SHELF")
        XCTAssertFalse(el("shelf.empty").exists)
        waitForHittable(shelfRoll("sungold200"))
        goToFridge()
        waitForHittable(el("fridge.door"))
        swipeStudioToShelf()
        waitForHittable(shelfRoll("sungold200"))
        goToFridge()

        // Down the hall to the darkroom door, through it, and back out.
        let sign = button("studio.labSign")
        waitForHittable(sign)
        sign.tap()
        let door = el("lab.door")
        waitUntilOnScreen(door)
        door.tap()
        waitFor(el("lab.root"))
        waitForLabel(el("lab.title"), "T H E   L A B")
        waitForValue(el("lab.title"), "gather")
        // Nobody handed anything in: an empty bench.
        XCTAssertTrue(el("lab.bringIn").label.contains("Bring photos in"))
        XCTAssertFalse(el("lab.develop").exists)
        XCTAssertFalse(el("lab.benchCount").exists)
        let leave = button("lab.leave")
        waitForHittable(leave)
        leave.tap()
        waitForGone(el("lab.root"))
        XCTAssertTrue(el("studio.root").exists)
    }
}
