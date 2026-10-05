import XCTest

/// The App Store screenshot rig drives the app with `RVDemo` + `-RVRoute`.
/// Those routes must keep landing on their scenes.
final class ScreenshotRigCompatTests: RevelaUITestCase {
    private func launchRig(route: String) {
        app.launchArguments = ["-UITestMode", "-RVDemo", "YES", "-RVRoute", route,
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func test_RVDemo_routes_stack_fridge_envelope_theater_camera_stillWork() {
        launchRig(route: "stack")
        waitForLabel(el("stack.stock"), "SUNGOLD 200")
        waitForLabel(el("stack.counter"), "1 / 7")
        app.terminate()

        launchRig(route: "fridge")
        waitForValue(el("fridge.door"), "open")
        XCTAssertTrue(el("fridge.stock.chrome64").exists)
        app.terminate()

        launchRig(route: "envelope")
        waitForLabel(el("envelope.caption"), "It's addressed to you. Flip it over.")
        app.terminate()

        launchRig(route: "theater")
        waitForLabel(el("projector.counter"), "1 / 7")
        app.terminate()

        launchRig(route: "camera")
        waitForLabel(el("camera.stock"), "DRUGSTORE 400")
        waitForLabel(el("camera.counter"), "08")
    }
}
