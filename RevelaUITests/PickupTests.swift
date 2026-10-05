import XCTest

/// Picking a print up off the fridge (or the wall).
final class PickupTests: RevelaUITestCase {
    func test_fridgeMagnet_opensPickup_rotate_deleteKeep_thenRevelaOnly_dismisses() {
        launchStudio()
        // Pinned at random spots, magnets can overlap: pick one in reach.
        waitFor(el("fridge.magnet.0"))
        let magnets = (0..<4).map { el("fridge.magnet.\($0)") }
        let inReach = NSPredicate { _, _ in magnets.contains { $0.exists && $0.isHittable } }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: inReach,
                                                                        object: nil)],
                                        timeout: timeout), .completed)
        guard let magnet = magnets.first(where: { $0.exists && $0.isHittable }) else {
            return XCTFail("no magnet in reach on the door")
        }
        magnet.tap()
        waitFor(el("pickup.root"))
        let rotate = button("pickup.rotate")
        waitForHittable(rotate)
        rotate.tap()
        XCTAssertTrue(el("pickup.root").exists)
        XCTAssertTrue(button("pickup.share").exists)

        button("pickup.delete").tap()
        waitFor(app.staticTexts["Delete this photo?"])
        keepFromDialog()
        waitForGone(app.staticTexts["Delete this photo?"])
        XCTAssertTrue(el("pickup.root").exists, "kept — still in hand")

        button("pickup.delete").tap()
        tapDialogButton("Delete from Revela only")
        waitForGone(el("pickup.root"))
        // A surviving print takes the deleted one's place on the door.
        waitFor(el("fridge.magnet.0"))
    }

    func test_wallPhoto_opensFramed_putDown() {
        launchStudio()
        let photo = el("fridge.wallPhoto.0")
        waitForHittable(photo)
        photo.tap()
        waitFor(el("pickup.root"))
        waitForHittable(button("pickup.delete"))
        el("pickup.putDown").coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        waitForGone(el("pickup.root"))
    }
}
