import XCTest

/// The camera body: counter, shutter, wind lever, flash, rewind and the
/// mail-off ritual — against the UI-test camera stub (no sensor, no prompt).
final class CameraTests: RevelaUITestCase {
    private func shutter() -> XCUIElement {
        let s = el("camera.shutter")
        waitForHittable(s)
        return s
    }

    func test_honestShot_counterAdvances_requiresWind_thenReady() {
        launch(fixture: "loaded")   // 3 of 12 shot
        waitForLabel(el("camera.counter"), "04")
        XCTAssertEqual(el("camera.mode").label, "HONEST ROLL")
        XCTAssertEqual(el("camera.status").label, "READY")
        shutter().tap()
        waitForLabel(el("camera.counter"), "05")
        waitForLabel(el("camera.status"), "WIND TO COCK THE SHUTTER")
        let lever = el("camera.windLever")
        waitForHittable(lever)
        drag(lever, from: CGVector(dx: 0.12, dy: 0.5), to: CGVector(dx: 1.0, dy: 0.5))
        waitForLabel(el("camera.status"), "READY")
        waitForGone(el("camera.windLever"))
    }

    func test_flashCycles_rewindCancel_keepsRoll_studioSheet_cameraButtonReturns() {
        launch(fixture: "loaded")
        waitForLabel(el("camera.counter"), "04")
        // Flash: off → auto → on → off.
        let flash = button("camera.flash")
        waitForLabelContaining(flash, "FLASH")
        flash.tap()
        waitForLabelContaining(flash, "AUTO")
        flash.tap()
        waitForLabelContaining(flash, "ON")
        flash.tap()
        waitForLabelContaining(flash, "FLASH")

        // An honest roll asks before rewinding early — and "keep shooting" keeps it.
        button("camera.rewind").tap()
        waitFor(app.staticTexts["Rewind early?"])
        XCTAssertTrue(app.buttons["Rewind — surrender unshot frames"].exists)
        keepFromDialog("Keep shooting")
        waitForGone(app.staticTexts["Rewind early?"])
        XCTAssertEqual(el("camera.counter").label, "04")

        // The studio as a sheet over the camera, and the way back.
        button("camera.studio").tap()
        let back = button("studio.cameraButton")
        waitForHittable(back)
        XCTAssertTrue(el("studio.root").exists)
        back.tap()
        waitForGone(button("studio.cameraButton"))
        waitForHittable(el("camera.shutter"))
        XCTAssertEqual(el("camera.counter").label, "04")
    }

    func test_rewindConfirm_dropOff_untilRevealDay_landsInStudio_parcelOnShelf() {
        launch(fixture: "loaded")
        button("camera.rewind").tap()
        tapDialogButton("Rewind — surrender unshot frames")
        waitFor(el("dropoff.caption"))
        let done = button("dropoff.done")
        waitForHittable(done)
        XCTAssertTrue(el("dropoff.caption").label.hasPrefix("Off to the lab. Ready"))
        done.tap()
        waitForGone(el("camera.root"))
        waitUntilOnScreen(el("studio.fridgeEnd"))
        goToShelf()
        waitForValue(shelfRoll("drugstore400"), "atLab")
    }

    func test_lastFrame_triggersMailOff() {
        launch(fixture: "loaded", ["-UITestFrames", "11"])
        waitForLabel(el("camera.counter"), "12")
        shutter().tap()
        waitFor(el("dropoff.caption"), "a full honest roll goes to the lab")
        let done = button("dropoff.done")
        waitForHittable(done)
        done.tap()
        waitFor(el("studio.root"))
        XCTAssertFalse(el("camera.root").exists)
    }

    func test_casualShots_noWind_lastFrame_developsStraightAway() {
        launch(fixture: "casual", ["-UITestFrames", "10"])
        waitForLabel(el("camera.mode"), "CASUAL ROLL")
        waitForLabel(el("camera.counter"), "11")
        shutter().tap()
        waitForLabel(el("camera.counter"), "12")
        XCTAssertEqual(el("camera.status").label, "READY")
        XCTAssertFalse(el("camera.windLever").exists, "casual film needs no winding")
        shutter().tap()
        waitForHittable(button("dropoff.done"))
        button("dropoff.done").tap()
        waitUntilOnScreen(el("studio.fridgeEnd"))
        goToShelf()
        // Casual film skips the wait: developed, sealed, delivered.
        waitForValue(shelfRoll("drugstore400"), "envelope")
    }

    func test_reel_showsTimeLeft_holdShutter_recordsScene_countdownDrops() {
        launch(fixture: "reel")
        waitForLabel(el("camera.counter"), "0:30")
        XCTAssertEqual(el("camera.counterTotal").label, "left")
        XCTAssertEqual(el("camera.status").label, "HOLD THE SHUTTER TO FILM")
        XCTAssertEqual(el("camera.stock").label, "TUNGSTEN 500T")
        // A tap is not a frame on a motion reel…
        shutter().tap()
        XCTAssertEqual(el("camera.counter").label, "0:30")
        // …a hold is a scene. The stubbed scene is a 2.5 s clip: 27.5 s left.
        shutter().press(forDuration: 1.2)
        waitForLabel(el("camera.counter"), "0:28")
        waitForLabel(el("camera.status"), "HOLD THE SHUTTER TO FILM")
    }
}
