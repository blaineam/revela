import XCTest
import StoreKitTest

/// The plans that include Revela, with real product data from Suite.storekit.
/// Its screenshots are the pictures App Review is sent for those plans.
final class SuiteTests: RevelaUITestCase {
    private var storeKit: SKTestSession?

    func testEveryPlanHasItsPlaceAndPrice() throws {
        let session = try SKTestSession(configurationFileNamed: "Suite")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        storeKit = session

        launchStudio(fixture: "empty", ["-UITestPlan", "free", "-UITestFilm", "sungold200"])
        let manual = button("fridge.manual")
        waitForHittable(manual)
        manual.tap()
        waitFor(el("manual.root"))
        let entry = button("manual.counter")
        scroll(to: entry, in: "manual.root")
        entry.tap()
        waitFor(el("plans.root"))

        let bundles: [(tier: String, plans: [(id: String, price: String)])] = [
            ("playerwon", [("playerwon.monthly", "$5.99"), ("playerwon.yearly", "$49.99")]),
            ("suite", [("suite.monthly", "$14.99"), ("suite.yearly", "$119.99")]),
            ("ultimate", [("ultimate.monthly", "$17.99"), ("ultimate.yearly", "$149.99"), ("ultimate.lifetime", "$499.99")])
        ]
        for bundle in bundles {
            let card = button("SuiteBundle.\(bundle.tier)")
            waitFor(card)
            scrollOnPlans(to: card)
            card.tap()
            for plan in bundle.plans {
                waitForLabelContaining(button("SuiteOffer.com.blaineam.revela.suite.\(plan.id)"), plan.price)
            }
            XCTAssertTrue(el("SuiteRenewalLine").exists)
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = "suite-plans-\(bundle.tier)"
            picture.lifetime = .keepAlways
            add(picture)
        }
        XCTAssertTrue(button("SuiteShowcaseRestore").exists)
        XCTAssertTrue(button("SuiteRedeemOfferCode").exists)
    }

    func testTheStudioLeadsToThePlans() {
        launchStudio(fixture: "empty", ["-UITestPlan", "free", "-UITestFilm", "sungold200"])
        let plans = button("SuitePlansButton")
        waitForLabel(plans, "Packs and plans")
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "studio-plans-button"
        picture.lifetime = .keepAlways
        add(picture)
        plans.tap()
        waitFor(el("plans.root"))
    }

    /// Swipes a page up until a tap would land on the element.
    private func scroll(to element: XCUIElement, in root: String) {
        waitFor(element)
        var tries = 0
        while !element.isHittable && tries < 16 {
            el(root).swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) scrolled into view")
    }
}
