import XCTest

/// The envelope reveal, and a roll coming home from the lab on launch.
final class RevealTests: RevelaUITestCase {
    func test_envelope_flip_seal_take_opensStack_CHROME64_1of4_thenShelfShowsBox() {
        launch(fixture: "demo", route: "shelf")
        let envelope = shelfRoll("chrome64")
        waitForHittable(envelope)
        XCTAssertEqual(envelope.value as? String, "envelope")
        envelope.tap()
        waitFor(el("envelope.root"))
        waitForLabel(el("envelope.caption"), "It's addressed to you. Flip it over.")
        el("envelope.face").tap()
        waitForLabel(el("envelope.caption"), "Pull the seal.")
        let seal = el("envelope.seal")
        waitForHittable(seal)
        // App-anchored (see drag(_:from:to:)): the seal is gone once pulled.
        let f = seal.frame
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: f.midX, dy: f.minY + f.height * 0.85))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -220)))
        waitForLabel(el("envelope.caption"), "Take them.")
        let prints = el("envelope.prints")
        waitForHittable(prints)
        prints.tap()
        waitForGone(el("envelope.root"))
        waitForLabel(el("stack.stock"), "CHROME 64")
        waitForLabel(el("stack.counter"), "1 / 4")
        button("stack.boxUp").tap()
        waitForGone(el("stack.root"))
        waitForValue(shelfRoll("chrome64"), "box")
    }

    func test_readyFixture_developsOnLaunch_envelopeArrives_ledgerStampCardShows_tapRetires() {
        launch(fixture: "ready")
        // Developing on launch files the roll — the ledger says so.
        let card = el("ledgerStamp.card")
        waitFor(card, "a newly filed entry slides in")
        XCTAssertTrue(card.label.contains("FILED"))
        card.tap()
        waitForGone(card)
        waitUntilOnScreen(el("studio.fridgeEnd"))
        goToShelf()
        waitForValue(shelfRoll("sungold200"), "envelope")
    }
}
