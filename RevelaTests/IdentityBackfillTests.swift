import XCTest
@testable import Revela

/// Prints developed before identities were written at encode time get
/// theirs once, losslessly, in the background.
final class IdentityBackfillTests: XCTestCase {

    /// A developed roll whose prints are on disk with no identity — what
    /// every still roll developed before f6dc2d8, and every Lab roll made
    /// before Lab prints carried one, looks like.
    @MainActor
    private func shelfWithOldPrints(_ count: Int = 2) throws -> (Shelf, RollStore, Roll) {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let roll = Roll.labRoll(stock: FilmStock.stock(for: "chrome25"), prints: count)
        store.adopt(roll)
        try FileManager.default.createDirectory(
            at: store.frameURL(roll, index: 1).deletingLastPathComponent(),
            withIntermediateDirectories: true)
        for frame in roll.frames {
            try Fixtures.heicData().write(to: store.frameURL(roll, index: frame.index))
        }
        for frame in roll.frames {
            XCTAssertNil(PhotoArchive.identity(ofStillAt: store.frameURL(roll, index: frame.index)),
                         "precondition: an old print has no identity")
        }
        return (shelf, store, roll)
    }

    @MainActor
    func test_oldPrintsGetTheirIdentityAndKeepTheirPixels() async throws {
        let (shelf, store, roll) = try shelfWithOldPrints()
        let before = try roll.frames.map { try Data(contentsOf: store.frameURL(roll, index: $0.index)) }

        await store.backfillPrintIdentitiesIfNeeded()?.value

        for (frame, original) in zip(roll.frames, before) {
            let url = store.frameURL(roll, index: frame.index)
            let identity = try XCTUnwrap(PhotoArchive.identity(ofStillAt: url))
            XCTAssertEqual(identity.frameID, frame.id)
            XCTAssertEqual(identity.rollID, roll.id)
            let a = try XCTUnwrap(Fixtures.rgba(of: original))
            let b = try XCTUnwrap(Fixtures.rgba(of: Data(contentsOf: url)))
            XCTAssertTrue(a.bytes == b.bytes && a.width == b.width && a.height == b.height,
                          "the backfill never touches pixels")
        }
        XCTAssertTrue(shelf.defaults.bool(forKey: RollStore.identityBackfillDoneKey))
        let leftovers = try FileManager.default.contentsOfDirectory(
            atPath: store.frameURL(roll, index: 1).deletingLastPathComponent().path)
        XCTAssertEqual(leftovers.sorted(), ["frame-01.heic", "frame-02.heic"], "no temp files left")
    }

    @MainActor
    func test_itRunsOnceAndOnlyOnce() async throws {
        let (shelf, store, roll) = try shelfWithOldPrints(1)
        await store.backfillPrintIdentitiesIfNeeded()?.value
        XCTAssertNil(store.backfillPrintIdentitiesIfNeeded(), "done means done")
        XCTAssertNil(shelf.store().backfillPrintIdentitiesIfNeeded(), "…across launches too")

        // A later unstamped print is not the backfill's business.
        let url = store.frameURL(roll, index: 1)
        try Fixtures.heicData().write(to: url)
        XCTAssertNil(shelf.store().backfillPrintIdentitiesIfNeeded())
        XCTAssertNil(PhotoArchive.identity(ofStillAt: url))
    }

    @MainActor
    func test_aPrintThatAlreadyHasAnIdentityIsLeftByteForByte() async throws {
        let (_, store, roll) = try shelfWithOldPrints(2)
        let first = store.frameURL(roll, index: 1)
        // Already carries an identity (say, written by a re-encode).
        var other = roll
        other.frames[0] = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)
        PhotoArchive.stamp(stillAt: first,
                           identityJSON: try XCTUnwrap(PhotoArchive.identityJSON(roll: other, frame: other.frames[0])))
        let stamped = try Data(contentsOf: first)

        await store.backfillPrintIdentitiesIfNeeded()?.value

        XCTAssertEqual(try Data(contentsOf: first), stamped, "an existing identity is never rewritten")
        XCTAssertEqual(PhotoArchive.identity(ofStillAt: store.frameURL(roll, index: 2))?.frameID,
                       roll.frames[1].id)
    }

    @MainActor
    func test_moviesMissingFilesAndJunkAreSkippedSafely() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let still = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)
        let missing = Frame(id: UUID(), index: 2, capturedAt: Date(), isRaw: false)
        let junk = Frame(id: UUID(), index: 3, capturedAt: Date(), isRaw: false)
        let movie = Frame(id: UUID(), index: 4, capturedAt: Date(), isRaw: false, isVideo: true)
        let roll = Roll(id: UUID(), stockID: "chrome25", capacity: 4, honest: false,
                        audioMode: .silent, service: .rush, loadedAt: Date(),
                        status: .developed, frames: [still, missing, junk, movie])
        store.adopt(roll)
        let dir = store.frameURL(roll, index: 1).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Fixtures.heicData().write(to: store.frameURL(roll, index: 1))
        try Data("not an image".utf8).write(to: store.frameURL(roll, index: 3))
        let movieURL = store.videoURL(roll, index: 4)
        try Data("movie bytes".utf8).write(to: movieURL)

        await store.backfillPrintIdentitiesIfNeeded()?.value

        XCTAssertEqual(PhotoArchive.identity(ofStillAt: store.frameURL(roll, index: 1))?.frameID, still.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.frameURL(roll, index: 2).path),
                       "a missing print is not conjured up")
        XCTAssertEqual(try Data(contentsOf: store.frameURL(roll, index: 3)), Data("not an image".utf8))
        XCTAssertEqual(try Data(contentsOf: movieURL), Data("movie bytes".utf8))
        XCTAssertTrue(shelf.defaults.bool(forKey: RollStore.identityBackfillDoneKey))
    }

    /// Rotation and the backfill take turns on a print — the backfill must
    /// never put back pixels from before a rotation.
    func test_theGateRunsOneRewriteOfAFileAtATime() async {
        let gate = PrintFileGate()
        let url = URL(fileURLWithPath: "/tmp/frame-01.heic")
        let log = Log()
        async let a: Void = gate.withFile(url) {
            await log.add("a-start"); try? await Task.sleep(nanoseconds: 50_000_000); await log.add("a-end")
        }
        async let b: Void = gate.withFile(url) {
            await log.add("b-start"); try? await Task.sleep(nanoseconds: 50_000_000); await log.add("b-end")
        }
        _ = await (a, b)
        let entries = await log.entries
        XCTAssertEqual(entries.count, 4)
        XCTAssertTrue(entries == ["a-start", "a-end", "b-start", "b-end"]
                      || entries == ["b-start", "b-end", "a-start", "a-end"], "\(entries)")
    }

    private actor Log {
        var entries: [String] = []
        func add(_ s: String) { entries.append(s) }
    }
}
