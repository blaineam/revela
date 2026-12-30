import XCTest
import StoreKitTest

/// The Miller Suite screen with real product data from Suite.storekit. Its
/// screenshot is the picture App Review is sent.
final class SuiteTests: RevelaUITestCase {
    private var storeKit: SKTestSession?

    func testSuiteScreenShowsAllPlans() throws {
        let session = try SKTestSession(configurationFileNamed: "Suite")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        storeKit = session

        launchStudio()
        let manual = button("fridge.manual")
        waitForHittable(manual)
        manual.tap()
        waitFor(el("manual.root"))

        let entry = button("manual.suite")
        waitFor(entry, "the entry shows once the plans load")
        var tries = 0
        while !entry.isHittable && tries < 10 {
            el("manual.root").swipeUp()
            tries += 1
        }
        entry.tap()
        waitFor(el("suite.root"))

        let plans = [("suite.monthly", "$14.99"), ("suite.yearly", "$119.99"),
                     ("playerwon.monthly", "$9.99"), ("playerwon.yearly", "$79.99"),
                     ("ultimate.monthly", "$17.99"), ("ultimate.yearly", "$149.99"),
                     ("ultimate.lifetime", "$499.99")]
        for (id, price) in plans {
            let row = button("suite.plan.\(id)")
            waitForLabelContaining(row, price)
        }
        XCTAssertTrue(button("suite.restore").exists)
        XCTAssertTrue(button("suite.redeem").exists)
        XCTAssertTrue(el("suite.renewal").exists)

        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "suite-plans"
        picture.lifetime = .keepAlways
        add(picture)
    }
}
