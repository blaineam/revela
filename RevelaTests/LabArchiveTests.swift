import XCTest
@testable import Revela

/// Prints made by hand in the Lab are archived exactly like developed camera
/// rolls: an identity written at encode time, delivery to the Revela album
/// under the same "Save to Photos" setting, and a restore that rebuilds them
/// as Lab rolls.
final class LabArchiveTests: XCTestCase {

    /// Records what the store hands to Photos, and answers with fake asset ids.
    private final class Deliveries {
        var calls: [(stills: [URL], movies: [URL])] = []
        var delivery: RollStore.PhotoDelivery {
            { [unowned self] stills, movies, done in
                self.calls.append((stills, movies))
                done((stills + movies).map { "asset-\($0.lastPathComponent)" })
            }
        }
    }

    private let stock = FilmStock.stock(for: "panchro400")

    /// What LabView does: develop each print with its planned identity.
    private func developedPrints(for plan: Roll) throws -> [Int: Data] {
        var prints: [Int: Data] = [:]
        for frame in plan.frames {
            let json = PhotoArchive.identityJSON(roll: plan, frame: frame)
            prints[frame.index] = try XCTUnwrap(FilmRenderer.shared.develop(
                latent: Fixtures.jpegData(), isRaw: false, stock: stock, identityJSON: json))
        }
        return prints
    }

    // MARK: - Identity at creation

    func test_aLabPlanIsADevelopedSealedHandDevelopedRoll() {
        let plan = Roll.labRoll(stock: stock, prints: 3)
        XCTAssertTrue(plan.handDeveloped)
        XCTAssertEqual(plan.status, .developed)
        XCTAssertFalse(plan.opened)
        XCTAssertFalse(plan.honest)
        XCTAssertEqual(plan.capacity, 3)
        XCTAssertEqual(plan.frames.map(\.index), [1, 2, 3])
        XCTAssertEqual(Set(plan.frames.map(\.id)).count, 3)
        XCTAssertEqual(plan.receivedAt, plan.loadedAt)
    }

    func test_labIdentitiesCarryTheLabMarkAndCameraOnesDont() throws {
        let plan = Roll.labRoll(stock: stock, prints: 1)
        let lab = try XCTUnwrap(PhotoArchive.identityJSON(roll: plan, frame: plan.frames[0]))
        XCTAssertTrue(lab.contains("\"lab\":true"))
        XCTAssertEqual(PhotoArchive.decodeIdentity(lab)?.lab, true)

        let camera = Roll(id: UUID(), stockID: "chrome25", capacity: 12, honest: true,
                          audioMode: .silent, service: .rush, loadedAt: Date(),
                          status: .developed,
                          frames: [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)])
        let json = try XCTUnwrap(PhotoArchive.identityJSON(roll: camera, frame: camera.frames[0]))
        XCTAssertFalse(json.contains("lab"), "camera identities are byte-for-byte what they were")
        XCTAssertNil(PhotoArchive.decodeIdentity(json)?.lab)
    }

    /// The print's identity is written by the develop's own encode, and lands
    /// on disk untouched — no second encode, no post-hoc stamp.
    @MainActor
    func test_labPrintsCarryTheirIdentityFromTheirOwnEncode() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let plan = Roll.labRoll(stock: stock, prints: 2)
        let prints = try developedPrints(for: plan)

        store.addLabRoll(plan, prints: prints)

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertEqual(roll.id, plan.id)
        for frame in roll.frames {
            let url = store.frameURL(roll, index: frame.index)
            XCTAssertEqual(try Data(contentsOf: url), prints[frame.index], "written as encoded")
            let identity = try XCTUnwrap(PhotoArchive.identity(ofStillAt: url))
            XCTAssertEqual(identity.rollID, roll.id)
            XCTAssertEqual(identity.frameID, frame.id)
            XCTAssertEqual(identity.index, frame.index)
            XCTAssertEqual(identity.stockID, "panchro400")
            XCTAssertEqual(identity.lab, true)
        }
    }

    @MainActor
    func test_aPrintThatFailedToDevelopIsLeftOutOfTheBox() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let plan = Roll.labRoll(stock: stock, prints: 3)
        let prints = try developedPrints(for: plan)

        store.addLabRoll(plan, prints: [1: prints[1]!, 3: prints[3]!])

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertEqual(roll.frames.map(\.index), [1, 3])
        XCTAssertFalse(shelf.exists(store.frameURL(roll, index: 2)))
        XCTAssertEqual(shelf.ledger.stats[.framesDeveloped], 2)
    }

    @MainActor
    func test_theSamePlanIsNeverShelvedTwice() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let plan = Roll.labRoll(stock: stock, prints: 1)
        let prints = try developedPrints(for: plan)
        store.addLabRoll(plan, prints: prints)
        store.addLabRoll(plan, prints: prints)
        XCTAssertEqual(store.rolls.count, 1)
        XCTAssertEqual(store.rollsDeveloped, 1)
    }

    @MainActor
    func test_handDevelopedSurvivesARelaunch() throws {
        let shelf = try Shelf(self)
        let plan = Roll.labRoll(stock: stock, prints: 1)
        shelf.store().addLabRoll(plan, prints: try developedPrints(for: plan))
        XCTAssertEqual(shelf.store().rolls.first?.handDeveloped, true)
    }

    // MARK: - Delivery to Photos

    @MainActor
    func test_labRollsAreDeliveredToPhotosLikeDevelopedRolls() throws {
        let shelf = try Shelf(self)
        let deliveries = Deliveries()
        let store = shelf.store(delivering: deliveries.delivery)
        let plan = Roll.labRoll(stock: stock, prints: 2)

        store.addLabRoll(plan, prints: try developedPrints(for: plan))

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertEqual(deliveries.calls.count, 1)
        XCTAssertEqual(deliveries.calls.first?.stills,
                       [store.frameURL(roll, index: 1), store.frameURL(roll, index: 2)])
        XCTAssertEqual(deliveries.calls.first?.movies, [])
        XCTAssertEqual(roll.frames.map(\.assetID), ["asset-frame-01.heic", "asset-frame-02.heic"],
                       "asset ids are remembered so deleting can reach the library")
        XCTAssertEqual(shelf.store().rolls.first?.frames.map(\.assetID),
                       ["asset-frame-01.heic", "asset-frame-02.heic"], "…and persisted")
        XCTAssertEqual(store.rollsDeveloped, 1, "a finished Lab roll counts toward the rating prompt")
    }

    @MainActor
    func test_saveToPhotosOffKeepsLabRollsOutOfTheLibraryButStillCounts() throws {
        let shelf = try Shelf(self)
        let deliveries = Deliveries()
        let store = RollStore(directory: shelf.dir, ledger: shelf.ledger, defaults: shelf.defaults,
                              deliversToPhotos: false, photoDelivery: deliveries.delivery)
        let plan = Roll.labRoll(stock: stock, prints: 1)

        store.addLabRoll(plan, prints: try developedPrints(for: plan))

        XCTAssertTrue(deliveries.calls.isEmpty)
        XCTAssertNil(store.rolls.first?.frames.first?.assetID)
        XCTAssertEqual(store.rollsDeveloped, 1)
    }

    /// The camera's develop goes through the very same delivery.
    @MainActor
    func test_developedCameraRollsUseTheSameDelivery() async throws {
        let shelf = try Shelf(self)
        let deliveries = Deliveries()
        let store = shelf.store(delivering: deliveries.delivery)
        store.loadRoll(stock: stock, capacity: 1, honest: false, service: .rush)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        await waitForDevelop(store)

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertEqual(deliveries.calls.map(\.stills), [[store.frameURL(roll, index: 1)]])
        XCTAssertEqual(roll.frames.first?.assetID, "asset-frame-01.heic")
        XCTAssertFalse(roll.handDeveloped)
    }

    // MARK: - Restore

    /// A Lab print read back out of the album rebuilds a Lab roll.
    func test_restoreRebuildsLabPrintsAsALabRoll() throws {
        let plan = Roll.labRoll(stock: stock, prints: 2)
        let identities = try developedPrints(for: plan).values.map {
            try XCTUnwrap(PhotoArchive.identity(fromImageData: $0))
        }
        let shell = PhotoArchive.rollShell(from: identities)
        XCTAssertTrue(shell.handDeveloped)
        XCTAssertEqual(shell.id, plan.id)
        XCTAssertEqual(shell.stockID, "panchro400")
        XCTAssertEqual(shell.capacity, 2)
        XCTAssertFalse(shell.honest)
        XCTAssertEqual(shell.status, .developed)
        let frames = identities.map(PhotoArchive.frame(from:)).sorted { $0.index < $1.index }
        XCTAssertEqual(frames.map(\.id), plan.frames.map(\.id))
    }

    func test_restoreKeepsCameraRollsCameraRolls() {
        let id = PhotoArchive.FrameIdentity(
            rollID: UUID(), frameID: UUID(), stockID: "chrome25", index: 1,
            capturedAt: Date(), isVideo: false, honest: true, capacity: 12,
            loadedAt: Date(), receivedAt: nil)
        XCTAssertFalse(PhotoArchive.rollShell(from: [id]).handDeveloped)
    }

    // MARK: - Lab rolls from before the flag

    private func legacyRollJSON(receivedOffset: TimeInterval, droppedOff: Bool = false,
                                honest: Bool = false, extra: String = "") -> Data {
        let loaded = 780_000_000.0
        let dropped = droppedOff ? "\"droppedOffAt\":\(loaded + 5)," : ""
        return Data("""
        {"id":"\(UUID().uuidString)","stockID":"panchro400","capacity":1,"honest":\(honest),
         "audioMode":"silent","service":"rush","loadedAt":\(loaded),"status":{"developed":{}},
         "frames":[{"id":"\(UUID().uuidString)","index":1,"capturedAt":\(loaded),"isRaw":false}],
         \(dropped)\(extra)"opened":true,"receivedAt":\(loaded + receivedOffset)}
        """.utf8)
    }

    func test_anOldLabRollIsRecognisedByItsShape() throws {
        let decoder = JSONDecoder()
        XCTAssertTrue(try decoder.decode(Roll.self, from: legacyRollJSON(receivedOffset: 0.001)).handDeveloped)
        XCTAssertFalse(try decoder.decode(Roll.self, from: legacyRollJSON(receivedOffset: 600)).handDeveloped,
                       "a camera roll took time to shoot and develop")
        XCTAssertFalse(try decoder.decode(Roll.self, from: legacyRollJSON(receivedOffset: 0, droppedOff: true)).handDeveloped)
        XCTAssertFalse(try decoder.decode(Roll.self, from: legacyRollJSON(receivedOffset: 0, honest: true)).handDeveloped)
        XCTAssertFalse(try decoder.decode(Roll.self, from: legacyRollJSON(
            receivedOffset: 0, extra: "\"handDeveloped\":false,")).handDeveloped, "the stored flag wins")
    }

    // MARK: - Backfill v2

    @MainActor
    private func shelfWithLabRoll(stampedBy stamp: (Roll, Frame, URL) throws -> Void)
        throws -> (Shelf, RollStore, Roll) {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let roll = Roll.labRoll(stock: stock, prints: 2)
        store.adopt(roll)
        try FileManager.default.createDirectory(
            at: store.frameURL(roll, index: 1).deletingLastPathComponent(),
            withIntermediateDirectories: true)
        for frame in roll.frames {
            let url = store.frameURL(roll, index: frame.index)
            try Fixtures.heicData().write(to: url)
            try stamp(roll, frame, url)
        }
        return (shelf, store, roll)
    }

    /// The v1 backfill already ran on this install: Lab prints it stamped
    /// lack the Lab mark. v2 runs anyway and adds it, losslessly.
    @MainActor
    func test_v2AddsTheLabMarkToPrintsV1Stamped() async throws {
        let (shelf, store, roll) = try shelfWithLabRoll { roll, frame, url in
            var camera = roll
            camera.handDeveloped = false
            PhotoArchive.stamp(stillAt: url, identityJSON: try XCTUnwrap(
                PhotoArchive.identityJSON(roll: camera, frame: frame)))
        }
        shelf.defaults.set(true, forKey: "printIdentityBackfill.v1")
        let before = try roll.frames.map { try Data(contentsOf: store.frameURL(roll, index: $0.index)) }
        XCTAssertNil(PhotoArchive.identity(ofStillAt: store.frameURL(roll, index: 1))?.lab)

        await store.backfillPrintIdentitiesIfNeeded()?.value

        for (frame, original) in zip(roll.frames, before) {
            let url = store.frameURL(roll, index: frame.index)
            let identity = try XCTUnwrap(PhotoArchive.identity(ofStillAt: url))
            XCTAssertEqual(identity.lab, true)
            XCTAssertEqual(identity.frameID, frame.id)
            let a = try XCTUnwrap(Fixtures.rgba(of: original))
            let b = try XCTUnwrap(Fixtures.rgba(of: Data(contentsOf: url)))
            XCTAssertTrue(a.bytes == b.bytes, "the mark never touches pixels")
        }
        XCTAssertTrue(shelf.defaults.bool(forKey: RollStore.identityBackfillDoneKey))
        XCTAssertNil(shelf.store().backfillPrintIdentitiesIfNeeded(), "done means done")
    }

    /// Prints that already carry the right identity are left byte for byte —
    /// including Lab prints made after this change and every camera print.
    @MainActor
    func test_v2LeavesCorrectIdentitiesAlone() async throws {
        let (_, store, roll) = try shelfWithLabRoll { roll, frame, url in
            PhotoArchive.stamp(stillAt: url, identityJSON: try XCTUnwrap(
                PhotoArchive.identityJSON(roll: roll, frame: frame)))
        }
        let camera = Roll(id: UUID(), stockID: "chrome25", capacity: 1, honest: true,
                          audioMode: .silent, service: .rush, loadedAt: Date(),
                          status: .developed,
                          frames: [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)])
        store.adopt(camera)
        let cameraURL = store.frameURL(camera, index: 1)
        try FileManager.default.createDirectory(at: cameraURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Fixtures.heicData().write(to: cameraURL)
        PhotoArchive.stamp(stillAt: cameraURL, identityJSON: try XCTUnwrap(
            PhotoArchive.identityJSON(roll: camera, frame: camera.frames[0])))

        let urls = roll.frames.map { store.frameURL(roll, index: $0.index) } + [cameraURL]
        let before = try urls.map { try Data(contentsOf: $0) }

        await store.backfillPrintIdentitiesIfNeeded()?.value

        XCTAssertEqual(try urls.map { try Data(contentsOf: $0) }, before)
        XCTAssertNil(PhotoArchive.identity(ofStillAt: cameraURL)?.lab)
    }

    func test_aForeignIdentityIsNeverReplacedByTheLabMark() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("frame-01.heic")
        try Fixtures.heicData().write(to: url)
        let other = Roll.labRoll(stock: stock, prints: 1)
        var otherCamera = other
        otherCamera.handDeveloped = false
        PhotoArchive.stamp(stillAt: url, identityJSON: try XCTUnwrap(
            PhotoArchive.identityJSON(roll: otherCamera, frame: otherCamera.frames[0])))
        let stamped = try Data(contentsOf: url)

        let mine = Roll.labRoll(stock: stock, prints: 1)
        XCTAssertFalse(PhotoArchive.backfillIdentity(
            stillAt: url, identityJSON: try XCTUnwrap(PhotoArchive.identityJSON(roll: mine, frame: mine.frames[0]))))
        XCTAssertEqual(try Data(contentsOf: url), stamped)
    }
}
