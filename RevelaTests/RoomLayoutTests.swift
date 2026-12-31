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

    func test_onlyAPhoneShapedCanvasWithAStatusColumnPutsIndicatorsTrailing() {
        func layout(_ w: CGFloat, _ h: CGFloat, inset: CGFloat) -> CameraView.ControlLayout {
            CameraView.controlLayout(canvas: CGSize(width: w, height: h), trailingInset: inset)
        }
        XCTAssertEqual(layout(466, 678, inset: 52), .indicatorsTrailing)   // Duo folded
        XCTAssertEqual(layout(393, 852, inset: 0), .bottomBar)             // ordinary iPhone
        XCTAssertEqual(layout(375, 667, inset: 0), .bottomBar)             // small iPhone
        XCTAssertEqual(layout(440, 956, inset: 0), .bottomBar)             // large iPhone
        XCTAssertEqual(layout(951, 669, inset: 52), .fullTrailing)         // Duo open
        XCTAssertEqual(layout(820, 1180, inset: 0), .fullTrailing)         // iPad portrait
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
        let zone = DogLane.blockedZone(fridgeMinX: 200, fridgeMaxX: 400)
        let lo = zone.lowerBound, hi = zone.upperBound
        XCTAssertEqual(lo, 200 - 60 - DogLane.bodyMargin)
        XCTAssertEqual(hi, 400 + DogLane.bodyMargin)
        // Door closed: free to roam.
        XCTAssertTrue(DogLane.dogCanAdvance(x: lo - 1, direction: 1, doorOpen: false, zone: zone))
        XCTAssertEqual(DogLane.allowedStep(x: lo - 5, direction: 1, want: 24, doorOpen: false, zone: zone), 24)
        // Door open: stops short of the zone from either side, never jumping in.
        XCTAssertFalse(DogLane.dogCanAdvance(x: lo - 0.5, direction: 1, doorOpen: true, zone: zone))
        XCTAssertFalse(DogLane.dogCanAdvance(x: hi + 0.5, direction: -1, doorOpen: true, zone: zone))
        XCTAssertEqual(DogLane.allowedStep(x: lo - 10, direction: 1, want: 24, doorOpen: true, zone: zone), 9, accuracy: 0.001)
        XCTAssertEqual(DogLane.allowedStep(x: hi + 10, direction: -1, want: 24, doorOpen: true, zone: zone), 9, accuracy: 0.001)
        XCTAssertEqual(DogLane.allowedStep(x: lo - 10, direction: -1, want: 24, doorOpen: true, zone: zone), 24)
        // Already inside when it opens: may only step out, never deeper.
        XCTAssertTrue(DogLane.dogCanAdvance(x: lo + 10, direction: -1, doorOpen: true, zone: zone))
        XCTAssertFalse(DogLane.dogCanAdvance(x: lo + 10, direction: 1, doorOpen: true, zone: zone))
        XCTAssertTrue(DogLane.dogCanAdvance(x: hi - 10, direction: 1, doorOpen: true, zone: zone))
        // Targets are clamped to the edge; a closed door leaves them alone.
        XCTAssertEqual(DogLane.reachableTarget(from: 20, target: 600, doorOpen: true, zone: zone), lo - 1)
        XCTAssertEqual(DogLane.reachableTarget(from: 20, target: 600, doorOpen: false, zone: zone), 600)
        XCTAssertEqual(DogLane.reachableTarget(from: lo + 10, target: 300, doorOpen: true, zone: zone), lo - 1)
        XCTAssertEqual(DogLane.reachableTarget(from: 700, target: 20, doorOpen: true, zone: zone), hi + 1)
    }

    /// Simulates a whole walk across a canvas while the door stays open: the
    /// dog must never end a stride inside the zone or on the far side.
    func test_dogCanNeverCrossAnOpenDoorZoneStrideByStride() {
        let zone = DogLane.blockedZone(fridgeMinX: 200, fridgeMaxX: 400)
        for startX in stride(from: CGFloat(10), through: 700, by: 7) where !zone.contains(startX) {
            for target in [CGFloat(10), 150, 300, 500, 700] {
                var x = startX, t = target
                let side = startX < zone.lowerBound ? -1 : 1
                for _ in 0..<200 {
                    t = DogLane.reachableTarget(from: x, target: t, doorOpen: true, zone: zone)
                    guard abs(t - x) > 0.5 else { break }
                    let dir: CGFloat = t > x ? 1 : -1
                    let step = DogLane.allowedStep(x: x, direction: dir, want: min(24, abs(t - x)),
                                                   doorOpen: true, zone: zone)
                    if step <= 0.5 { break }
                    x += step * dir
                    XCTAssertFalse(zone.contains(x), "entered zone from \(startX) to \(target)")
                    XCTAssertEqual(x < zone.lowerBound ? -1 : 1, side, "crossed from \(startX) to \(target)")
                }
            }
        }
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
            XCTAssertLessThanOrEqual(gridW + 2 * FridgeShelfLayout.sideMargin, interior.width + 0.5, "width at \(c)")
            let rowsH = 4 * (FridgeShelfLayout.boxHeight * s + FridgeShelfLayout.shelfLip)
            XCTAssertLessThanOrEqual(rowsH + 2 * FridgeShelfLayout.verticalMargin, interior.height + 0.5, "height at \(c)")
        }
    }
}
