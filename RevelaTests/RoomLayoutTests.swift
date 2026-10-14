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

    func test_phoneShapedCanvasesPutIndicatorsTrailingKeepingShutterBottom() {
        XCTAssertEqual(CameraView.controlLayout(canvas: CGSize(width: 466, height: 678)), .indicatorsTrailing)
        XCTAssertEqual(CameraView.controlLayout(canvas: CGSize(width: 393, height: 852)), .indicatorsTrailing)
        XCTAssertEqual(CameraView.controlLayout(canvas: CGSize(width: 951, height: 669)), .fullTrailing)
        XCTAssertEqual(CameraView.controlLayout(canvas: CGSize(width: 820, height: 1180)), .fullTrailing)
    }

    func test_wallDecorNeverOverlapsFridgeOrEachOther() {
        let canvases = [CGSize(width: 393, height: 874), CGSize(width: 466, height: 678),
                        CGSize(width: 951, height: 669), CGSize(width: 820, height: 1180),
                        CGSize(width: 1180, height: 820), CGSize(width: 852, height: 393)]
        for c in canvases {
            let plan = WallDecorLayout(canvas: c)
            XCTAssertEqual(plan.fridgeBottom, RoomFloor.standingBottom(canvasHeight: c.height), accuracy: 0.001)
            let fridge = CGRect(x: plan.fridgeMinX, y: plan.fridgeTop,
                                width: plan.fridgeWidth, height: plan.fridgeHeight)
            var rects: [CGRect] = []
            for piece in WallDecorLayout.Piece.allCases {
                let p = plan.center(of: piece), h = plan.halfSize(of: piece)
                let r = CGRect(x: p.x - h.width, y: p.y - h.height, width: h.width * 2, height: h.height * 2)
                XCTAssertFalse(r.intersects(fridge), "\(piece) hidden by fridge at \(c)")
                XCTAssertGreaterThanOrEqual(r.minX, 0, "\(piece) off-canvas at \(c)")
                XCTAssertLessThanOrEqual(r.maxX, c.width, "\(piece) off-canvas at \(c)")
                for o in rects { XCTAssertFalse(r.intersects(o), "\(piece) overlaps at \(c)") }
                rects.append(r)
            }
        }
    }

    func test_finderFitsAvailableSpaceAtFilmAspect() {
        let f = CameraView.finderSize(available: CGSize(width: 320, height: 520))
        XCTAssertEqual(f.height / f.width, 1.5, accuracy: 0.001)
        XCTAssertLessThanOrEqual(f.width, 320 - 24)
        XCTAssertLessThanOrEqual(f.height, 520 - 28)
        XCTAssertEqual(CameraView.finderSize(available: .zero), .zero)
    }

    func test_statusColumnExtraOnlyWhenAnInsetIsReported() {
        XCTAssertEqual(CameraView.trailingStatusExtra(reportedInset: 0), 0)
        XCTAssertEqual(CameraView.trailingStatusExtra(reportedInset: 52), 32)
        XCTAssertEqual(CameraView.trailingStatusExtra(reportedInset: 90), 0)
    }

    func test_dogWaitsOutAnOpenDoorAndResumesWhenItCloses() {
        let zone = DogLane.blockedZone(fridgeMinX: 200, fridgeMaxX: 400)   // 140...400
        // Door closed: free to roam.
        XCTAssertTrue(DogLane.dogCanAdvance(x: 139, direction: 1, doorOpen: false, zone: zone))
        // Door open: stops short of the zone from either side.
        XCTAssertFalse(DogLane.dogCanAdvance(x: 139.5, direction: 1, doorOpen: true, zone: zone))
        XCTAssertFalse(DogLane.dogCanAdvance(x: 401, direction: -1, doorOpen: true, zone: zone))
        XCTAssertTrue(DogLane.dogCanAdvance(x: 100, direction: 1, doorOpen: true, zone: zone))
        XCTAssertTrue(DogLane.dogCanAdvance(x: 500, direction: -1, doorOpen: true, zone: zone))
        // Already inside when it opens: may only step out, never deeper.
        XCTAssertTrue(DogLane.dogCanAdvance(x: 160, direction: -1, doorOpen: true, zone: zone))
        XCTAssertFalse(DogLane.dogCanAdvance(x: 160, direction: 1, doorOpen: true, zone: zone))
        XCTAssertTrue(DogLane.dogCanAdvance(x: 380, direction: 1, doorOpen: true, zone: zone))
        // Targets are clamped to the edge; closed door leaves them alone.
        XCTAssertEqual(DogLane.reachableTarget(from: 60, target: 500, doorOpen: true, zone: zone), 139)
        XCTAssertEqual(DogLane.reachableTarget(from: 60, target: 500, doorOpen: false, zone: zone), 500)
        XCTAssertEqual(DogLane.reachableTarget(from: 160, target: 300, doorOpen: true, zone: zone), 139)
        XCTAssertEqual(DogLane.reachableTarget(from: 500, target: 50, doorOpen: true, zone: zone), 401)
    }

    func test_statusGroupStartsBelowTheStatusBlockOnlyWhenOneIsReported() {
        XCTAssertEqual(CameraView.statusClearTop(reportedInset: 0, topInset: 59), 14)
        XCTAssertGreaterThanOrEqual(CameraView.statusClearTop(reportedInset: 52, topInset: 0),
                                    CameraView.statusBlockBottom - 70)
    }

    func test_filmBoxesAlwaysFitTheFridgeInterior() {
        for c in [CGSize(width: 393, height: 874), CGSize(width: 466, height: 678),
                  CGSize(width: 951, height: 669), CGSize(width: 820, height: 1180)] {
            let plan = WallDecorLayout(canvas: c)
            let interior = CGSize(width: plan.fridgeWidth, height: plan.fridgeHeight)
            let s = FridgeShelfLayout.boxScale(interior: interior)
            XCTAssertLessThanOrEqual(s, 1)
            XCTAssertGreaterThan(s, 0)
            let gridW = 3 * FridgeShelfLayout.boxWidth * s + 2 * FridgeShelfLayout.gap
            XCTAssertLessThanOrEqual(gridW + 2 * FridgeShelfLayout.sideMargin, max(interior.width, 0) + 0.5, "width at \(c)")
            let rowsH = 4 * (FridgeShelfLayout.boxHeight * s + FridgeShelfLayout.shelfLip)
            XCTAssertLessThanOrEqual(rowsH + 2 * FridgeShelfLayout.verticalMargin, interior.height + 0.5, "height at \(c)")
        }
    }
}
