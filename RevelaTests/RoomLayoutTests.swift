import XCTest
@testable import Revela

/// The floor line is the one place furniture rests; the camera's control
/// column goes trailing on wide canvases.
final class RoomLayoutTests: XCTestCase {

    func test_furnitureStandsOnTheFloorAtEveryCanvasHeight() {
        for h in [678.0, 669.0, 852.0, 1180.0, 1366.0] {
            let floor = RoomFloor.floorTop(canvasHeight: h)
            let feet = RoomFloor.standingBottom(canvasHeight: h)
            XCTAssertEqual(floor, h * RoomFloor.fraction, accuracy: 0.001)
            XCTAssertEqual(feet - floor, RoomFloor.footSink, accuracy: 0.001)
        }
    }

    func test_controlsGoTrailingOnWideCanvasesOnly() {
        XCTAssertTrue(CameraView.controlsOnTrailingEdge(canvas: CGSize(width: 951, height: 669)))   // Duo open
        XCTAssertTrue(CameraView.controlsOnTrailingEdge(canvas: CGSize(width: 852, height: 393)))   // phone landscape
        XCTAssertTrue(CameraView.controlsOnTrailingEdge(canvas: CGSize(width: 820, height: 1180)))  // iPad portrait
        XCTAssertFalse(CameraView.controlsOnTrailingEdge(canvas: CGSize(width: 393, height: 852)))  // phone portrait
        XCTAssertFalse(CameraView.controlsOnTrailingEdge(canvas: CGSize(width: 466, height: 678)))  // Duo folded
    }
}
