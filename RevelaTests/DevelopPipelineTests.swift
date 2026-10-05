import XCTest
import AVFoundation
@testable import Revela

/// The trip from latent to print: what develops, when, what is cleaned up,
/// and how a crashed develop is repaired.
final class DevelopPipelineTests: XCTestCase {

    private let stock = FilmStock.stock(for: "sungold200")

    /// A casual (non-honest) roll is ready the moment it's full: it goes
    /// straight through the developer.
    @MainActor
    func test_aCasualRollDevelopsAsSoonAsItIsFull() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: stock, capacity: 2, honest: false, service: .sendAway)
        store.recordCapture(Capture(data: Fixtures.heicData(width: 96, height: 64), isRaw: false))
        let before = Date()
        store.recordCapture(Capture(data: Fixtures.heicData(width: 96, height: 64), isRaw: false))
        let id = try XCTUnwrap(store.rolls.first?.id)
        XCTAssertTrue(store.developingRollIDs.contains(id), "casual rolls don't wait for the lab")

        await waitForDevelop(store)

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertEqual(roll.status, .developed)
        XCTAssertFalse(roll.opened, "sealed until the reveal ritual")
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(roll.receivedAt), before)
        for frame in roll.frames {
            let out = store.frameURL(roll, index: frame.index)
            let data = try Data(contentsOf: out)
            XCTAssertEqual(Fixtures.pixelSize(of: data), CGSize(width: 96, height: 64),
                           "developed at full capture resolution")
            XCTAssertFalse(shelf.exists(store.latentURL(roll, frame: frame)),
                           "the negative is discarded once the print exists")
        }
        XCTAssertEqual(shelf.ledger.stats[.rollsDeveloped], 1)
        XCTAssertEqual(shelf.ledger.stats[.framesDeveloped], 2)
        XCTAssertEqual(shelf.ledger.stats[.honestRollsDeveloped], 0)
        XCTAssertNil(store.developProgress[roll.id], "the hourglass is put away")
        XCTAssertEqual(shelf.store().rolls.first?.status, .developed, "persisted")
    }

    /// "Restore boxes from Photos" finds stills by the identity in their
    /// EXIF UserComment, written by `PhotoArchive.stamp(stillAt:)` after the
    /// develop. Developed prints are HEIC.
    @MainActor
    func test_developedPrintsCarryTheirIdentity() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: stock, capacity: 1, honest: false, service: .rush)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        await waitForDevelop(store)
        let roll = try XCTUnwrap(store.rolls.first)
        let data = try Data(contentsOf: store.frameURL(roll, index: 1))
        // KNOWN BUG (reported, not fixed here): ImageIO's lossless
        // CGImageDestinationCopyImageSource returns true for HEIC but drops
        // the merged exif:UserComment, so developed HEIC prints carry no
        // identity and Photos restore cannot rebuild still rolls. JPEG works.
        XCTExpectFailure("HEIC prints lose the EXIF identity stamp (PhotoArchive.stamp)")
        let identity = PhotoArchive.identity(fromImageData: data)
        XCTAssertEqual(identity?.rollID, roll.id)
        XCTAssertEqual(identity?.frameID, roll.frames.first?.id)
    }

    /// `rollsDeveloped` drives the rating prompt. It must count a developed
    /// roll whether or not prints are also delivered to Photos.
    @MainActor
    func test_theInstallCounterCountsWithPhotosDeliveryOff() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()   // deliversToPhotos: false
        store.loadRoll(stock: stock, capacity: 1, honest: false, service: .rush)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        await waitForDevelop(store)
        XCTAssertEqual(store.rolls.first?.status, .developed)
        XCTAssertEqual(store.rollsDeveloped, 1)
    }

    /// An honest roll waits out the lab, then develops on the next pass.
    @MainActor
    func test_anHonestRollDevelopsOnlyOnceItsTimeHasCome() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: stock, capacity: 1, honest: true, service: .sendAway)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        var roll = try XCTUnwrap(store.rolls.first)

        store.developIfReady()
        XCTAssertTrue(store.developingRollIDs.isEmpty, "three days have not passed")

        roll.status = .atLab(ready: Date().addingTimeInterval(-1))
        store.adopt(roll)
        store.developIfReady()
        XCTAssertTrue(store.developingRollIDs.contains(roll.id))
        await waitForDevelop(store)

        XCTAssertEqual(store.rolls.first?.status, .developed)
        XCTAssertEqual(shelf.ledger.stats[.honestRollsDeveloped], 1)
        XCTAssertEqual(shelf.ledger.stats[.honestRollsShotToTheEnd], 1)
        XCTAssertEqual(shelf.ledger.stats[.sendAwayRollsDeveloped], 1)
    }

    /// A print sitting next to its still-existing negative is a torso from a
    /// develop that died mid-write: it is redone, not blessed.
    @MainActor
    func test_aTorsoBesideItsNegativeIsRedeveloped() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = Roll.new(stock: stock, capacity: 1, honest: true,
                            audioMode: .silent, service: .rush)
        let frame = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)
        roll.frames = [frame]
        roll.status = .atLab(ready: Date().addingTimeInterval(-60))
        try FileManager.default.createDirectory(at: shelf.rollDir(roll.id),
                                                withIntermediateDirectories: true)
        try Fixtures.heicData(width: 50, height: 40).write(to: store.latentURL(roll, frame: frame))
        try Data("half a heic".utf8).write(to: store.frameURL(roll, index: 1))
        store.adopt(roll)

        store.developIfReady()
        await waitForDevelop(store)

        let print = try Data(contentsOf: store.frameURL(roll, index: 1))
        XCTAssertEqual(Fixtures.pixelSize(of: print), CGSize(width: 50, height: 40),
                       "the torso was replaced by a real print")
        XCTAssertFalse(shelf.exists(store.latentURL(roll, frame: frame)))
    }

    /// A finished print with no negative left is kept as-is.
    @MainActor
    func test_aFinishedPrintIsNotRedeveloped() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = Roll.new(stock: stock, capacity: 1, honest: false,
                            audioMode: .silent, service: .rush)
        let frame = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)
        roll.frames = [frame]
        roll.status = .atLab(ready: Date().addingTimeInterval(-60))
        try FileManager.default.createDirectory(at: shelf.rollDir(roll.id),
                                                withIntermediateDirectories: true)
        let finished = Fixtures.jpegData(width: 30, height: 20)
        try finished.write(to: store.frameURL(roll, index: 1))
        store.adopt(roll)

        store.developIfReady()
        await waitForDevelop(store)

        XCTAssertEqual(try Data(contentsOf: store.frameURL(roll, index: 1)), finished)
        XCTAssertEqual(store.rolls.first?.status, .developed)
    }

    /// The crash-repair pass: a DEVELOPED roll whose movie negative still
    /// exists had its reel cut short. The torso is removed, the reel
    /// re-developed — and the ledger, which already has the roll, is not
    /// written twice.
    @MainActor
    func test_crashRepairRedevelopsAReelTorsoWithoutDoubleFiling() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = Roll.new(stock: FilmStock.stock(for: "motion8"), capacity: 1, honest: true,
                            audioMode: .silent, service: .rush, reelSeconds: 10)
        let frame = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false,
                          isVideo: true, duration: 1)
        roll.frames = [frame]
        roll.status = .developed
        roll.opened = true
        try FileManager.default.createDirectory(at: shelf.rollDir(roll.id),
                                                withIntermediateDirectories: true)
        let latent = store.latentURL(roll, frame: frame)
        try await Fixtures.writeMovie(to: latent, frames: 12)
        let out = store.videoURL(roll, index: 1)
        try Data("unfinalized mdat".utf8).write(to: out)
        store.adopt(roll)
        shelf.ledger.fileOnce(roll: roll.id, .rollDeveloped(.init(
            stockID: "motion8", frames: 1, honest: true, shotToTheEnd: false,
            service: .rush, isReel: true, carryDays: 0)))

        store.developIfReady()
        XCTAssertTrue(store.developingRollIDs.contains(roll.id), "the torso is noticed")
        await waitForDevelop(store, timeout: 120)

        XCTAssertFalse(shelf.exists(latent), "the repair finished the job")
        let asset = AVURLAsset(url: out)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertEqual(tracks.count, 1, "the reel is a real movie now")
        XCTAssertEqual(shelf.ledger.stats[.rollsDeveloped], 1, "filed once, however often developed")
        XCTAssertEqual(shelf.ledger.stats[.reelsDeveloped], 1)

        // Nothing left to repair: a further pass does no work.
        store.developIfReady()
        XCTAssertTrue(store.developingRollIDs.isEmpty)
    }

    @MainActor
    func test_aDevelopedRollWithNoNegativesIsLeftAlone() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = Roll.new(stock: stock, capacity: 1, honest: false,
                            audioMode: .silent, service: .rush)
        roll.frames = [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false,
                             isVideo: true, duration: 1)]
        roll.status = .developed
        store.adopt(roll)
        store.developIfReady()
        XCTAssertTrue(store.developingRollIDs.isEmpty)
    }
}
