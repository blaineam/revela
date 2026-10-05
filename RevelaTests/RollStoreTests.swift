import XCTest
@testable import Revela

/// An isolated shelf for one test: a temp Documents, a private defaults
/// suite and an in-memory ledger. Cleaned up when the test ends.
@MainActor
struct Shelf {
    let dir: URL
    let defaults: UserDefaults
    let ledger: Ledger

    init(_ test: XCTestCase) throws {
        dir = try Fixtures.tempDirectory()
        let (d, suite) = Fixtures.defaults()
        defaults = d
        ledger = Ledger(loadingFromDisk: false)
        let dir = self.dir
        test.addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
            UserDefaults().removePersistentDomain(forName: suite)
        }
    }

    /// A store over this shelf — call again to simulate a relaunch.
    func store() -> RollStore {
        RollStore(directory: dir, ledger: ledger, defaults: defaults)
    }

    /// A store that delivers to Photos through `delivery` instead of the library.
    func store(delivering delivery: @escaping RollStore.PhotoDelivery) -> RollStore {
        RollStore(directory: dir, ledger: ledger, defaults: defaults,
                  deliversToPhotos: true, photoDelivery: delivery)
    }

    var indexURL: URL { dir.appendingPathComponent("rolls.json") }
    func rollDir(_ id: UUID) -> URL { dir.appendingPathComponent("rolls/\(id.uuidString)") }
    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
}

private let chrome = FilmStock.stock(for: "chrome25")
private let panchro = FilmStock.stock(for: "panchro400")

// MARK: - Persistence

final class RollPersistenceTests: XCTestCase {

    @MainActor
    func test_rollsRoundTripThroughTheIndex() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: panchro, capacity: 24, honest: true, audioMode: .vinyl,
                       service: .overnight, reelSeconds: nil)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        let original = try XCTUnwrap(store.currentRoll)

        let relaunched = shelf.store()
        let back = try XCTUnwrap(relaunched.rolls.first { $0.id == original.id })
        XCTAssertEqual(relaunched.rolls.count, 1)
        XCTAssertEqual(back.stockID, "panchro400")
        XCTAssertEqual(back.capacity, 24)
        XCTAssertTrue(back.honest)
        XCTAssertEqual(back.audioMode, .vinyl)
        XCTAssertEqual(back.service, .overnight)
        XCTAssertEqual(back.status, .loaded)
        XCTAssertEqual(back.frames.map(\.id), original.frames.map(\.id))
        XCTAssertEqual(back.loadedAt.timeIntervalSinceReferenceDate,
                       original.loadedAt.timeIntervalSinceReferenceDate, accuracy: 0.001)
        XCTAssertEqual(relaunched.currentRoll?.id, original.id, "the camera is still loaded")
    }

    /// A rolls.json written before audioMode/opened/receivedAt/droppedOffAt
    /// existed must still decode — load() swallows decode errors, so a
    /// failure here would empty the whole shelf on update.
    @MainActor
    func test_aLegacyIndexWithoutNewerKeysStillDecodes() throws {
        let shelf = try Shelf(self)
        let rollID = UUID(), frameID = UUID()
        let legacy = """
        [{"id":"\(rollID.uuidString)","stockID":"chrome25","capacity":12,"honest":true,
          "service":"sendAway","loadedAt":700000000,
          "status":{"developed":{}},
          "frames":[{"id":"\(frameID.uuidString)","index":1,"capturedAt":700000100}]}]
        """
        try Data(legacy.utf8).write(to: shelf.indexURL)

        let store = shelf.store()
        let roll = try XCTUnwrap(store.rolls.first, "a legacy index must not empty the shelf")
        XCTAssertEqual(roll.id, rollID)
        XCTAssertEqual(roll.audioMode, .silent)
        XCTAssertTrue(roll.opened, "old boxes were never sealed")
        XCTAssertNil(roll.receivedAt)
        XCTAssertNil(roll.droppedOffAt)
        XCTAssertNil(roll.reelSeconds)
        XCTAssertNil(roll.carryDays, "an unknown carry is never guessed")
        XCTAssertEqual(roll.status, .developed)
        let frame = try XCTUnwrap(roll.frames.first)
        XCTAssertEqual(frame.id, frameID)
        XCTAssertFalse(frame.isRaw)
        XCTAssertFalse(frame.isVideo)
        XCTAssertNil(frame.duration)
        XCTAssertNil(frame.assetID)
    }

    @MainActor
    func test_atLabReadyDateSurvivesARelaunch() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 1, honest: true, service: .sendAway)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        guard case .atLab(let ready) = try XCTUnwrap(store.rolls.first).status else {
            return XCTFail("a full honest roll goes to the lab")
        }
        guard case .atLab(let readyBack) = try XCTUnwrap(shelf.store().rolls.first).status else {
            return XCTFail("status lost on relaunch")
        }
        XCTAssertEqual(readyBack.timeIntervalSinceReferenceDate,
                       ready.timeIntervalSinceReferenceDate, accuracy: 0.001)
    }

    /// A corrupt index loads as an empty shelf — but must not take the
    /// negatives on disk with it.
    @MainActor
    func test_aCorruptIndexLeavesTheFilesAlone() throws {
        let shelf = try Shelf(self)
        try Data("{ not json".utf8).write(to: shelf.indexURL)
        let orphan = shelf.rollDir(UUID()).appendingPathComponent("frame-01.heic")
        try FileManager.default.createDirectory(at: orphan.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Fixtures.heicData().write(to: orphan)

        let store = shelf.store()
        XCTAssertTrue(store.rolls.isEmpty)
        XCTAssertTrue(shelf.exists(orphan), "loading must never delete frames")
        XCTAssertEqual(try String(contentsOf: shelf.indexURL, encoding: .utf8), "{ not json",
                       "loading alone must not rewrite the index")
    }

    private func unreadableCopies(_ shelf: Shelf) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: shelf.dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("rolls.unreadable-") }
    }

    /// A corrupt index must survive the first mutation after launch: its
    /// exact bytes are kept aside before anything can save over them.
    @MainActor
    func test_aCorruptIndexSurvivesALaterMutation() throws {
        let shelf = try Shelf(self)
        let corrupt = Data("{ not json".utf8)
        try corrupt.write(to: shelf.indexURL)

        let store = shelf.store()
        XCTAssertTrue(store.rolls.isEmpty)
        store.loadRoll(stock: panchro, capacity: 12, honest: false, service: .rush)

        let copies = try unreadableCopies(shelf)
        XCTAssertEqual(copies.count, 1, "the unreadable index is kept aside")
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(copies.first)), corrupt,
                       "byte for byte")
        XCTAssertEqual(shelf.store().rolls.count, 1, "the new roll still saves")

        // Relaunching over the same bad bytes doesn't pile up copies.
        try corrupt.write(to: shelf.indexURL)
        _ = shelf.store()
        _ = shelf.store()
        XCTAssertEqual(try unreadableCopies(shelf).count, 1)
    }

    /// A rolls.json from a newer Revela: unknown keys are ignored, and a
    /// roll this build can't decode (an unknown status, say) costs nothing —
    /// every readable roll is kept, and the unreadable one is carried.
    @MainActor
    func test_aNewerSchemaIndexDoesNotWipeTheShelf() throws {
        let shelf = try Shelf(self)
        let known = UUID(), future = UUID(), frameID = UUID()
        let newer = """
        [{"id":"\(known.uuidString)","stockID":"chrome25","capacity":12,"honest":true,
          "service":"rush","loadedAt":700000000,"status":{"developed":{}},
          "someFutureKey":{"nested":[1,2,3]},
          "frames":[{"id":"\(frameID.uuidString)","index":1,"capturedAt":700000100,
                     "futureFrameKey":"x"}]},
         {"id":"\(future.uuidString)","stockID":"chrome25","capacity":12,"honest":true,
          "service":"rush","loadedAt":700000000,"status":{"inTheMail":{}},
          "frames":[]}]
        """
        try Data(newer.utf8).write(to: shelf.indexURL)

        let store = shelf.store()
        XCTAssertEqual(store.rolls.map(\.id), [known], "every readable roll is kept")
        XCTAssertEqual(store.rolls.first?.frames.map(\.id), [frameID])
        XCTAssertEqual(store.unreadableRolls.count, 1)

        store.loadRoll(stock: panchro, capacity: 12, honest: false, service: .rush)
        XCTAssertEqual(Set(shelf.store().rolls.map(\.id)).count, 2)
        XCTAssertTrue(shelf.store().rolls.contains { $0.id == known })
        XCTAssertTrue(try unreadableCopies(shelf).isEmpty,
                      "nothing is lost, so nothing needs copying aside")
    }

    /// The downgrade-then-upgrade case: a roll only a newer Revela can read
    /// rides through this build's saves byte for byte.
    @MainActor
    func test_aRollThisBuildCannotReadIsWrittenBackUnchanged() throws {
        let shelf = try Shelf(self)
        let known = UUID(), future = UUID()
        let futureRoll = """
        {"id":"\(future.uuidString)","stockID":"aurora800","capacity":36,"honest":true,
          "service":"rush","loadedAt":700000000,"status":{"inTheMail":{"tracking":"RV-1, \\"quoted\\" [x]"}},
          "frames":[{"id":"\(UUID().uuidString)","index":1,"capturedAt":700000100,"hologram":true}],
          "aKeyFromTheFuture":[1.50,{"deep":null}]}
        """
        let index = """
        [
          {"id":"\(known.uuidString)","stockID":"chrome25","capacity":12,"honest":false,
           "service":"rush","loadedAt":700000000,"status":{"developed":{}},"frames":[]},
          \(futureRoll)
        ]
        """
        try Data(index.utf8).write(to: shelf.indexURL)

        // Several saves, and a relaunch between them.
        let store = shelf.store()
        store.loadRoll(stock: panchro, capacity: 12, honest: false, service: .rush)
        let relaunched = shelf.store()
        relaunched.markOpened(try XCTUnwrap(relaunched.rolls.first { $0.id == known }))
        XCTAssertEqual(relaunched.unreadableRolls.map(\.bytes), [Data(futureRoll.utf8)])

        let written = try Data(contentsOf: shelf.indexURL)
        let elements = try XCTUnwrap(RawJSON.arrayElements(of: written))
        XCTAssertTrue(elements.contains(Data(futureRoll.utf8)),
                      "the newer roll is written back exactly as it was read")
        XCTAssertEqual(elements.count, 3)
        XCTAssertEqual(Set(shelf.store().rolls.map(\.id)).count, 2, "and the readable ones still read")
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: written) as? [Any],
                        "the index stays valid JSON")
        XCTAssertTrue(try unreadableCopies(shelf).isEmpty)
    }

    /// A roll this build couldn't read but has since brought home in a form
    /// it can (restored from Photos) isn't written twice.
    @MainActor
    func test_aRestoredRollReplacesItsUnreadableCopy() throws {
        let shelf = try Shelf(self)
        let id = UUID()
        try Data("""
        [{"id":"\(id.uuidString)","stockID":"chrome25","capacity":12,"honest":true,
          "service":"rush","loadedAt":700000000,"status":{"inTheMail":{}},"frames":[]}]
        """.utf8).write(to: shelf.indexURL)
        let store = shelf.store()
        XCTAssertTrue(store.rolls.isEmpty)

        store.adopt(Roll(id: id, stockID: "chrome25", capacity: 12, honest: true,
                         audioMode: .silent, service: .rush, loadedAt: Date(),
                         status: .developed, frames: []))

        let elements = try XCTUnwrap(RawJSON.arrayElements(of: Data(contentsOf: shelf.indexURL)))
        XCTAssertEqual(elements.count, 1)
        XCTAssertEqual(shelf.store().rolls.map(\.id), [id])
    }

    /// Unknown keys alone are not a decode failure — no backup, no loss.
    @MainActor
    func test_unknownKeysAloneAreReadCleanly() throws {
        let shelf = try Shelf(self)
        let id = UUID()
        try Data("""
        [{"id":"\(id.uuidString)","stockID":"chrome25","capacity":12,"honest":true,
          "service":"rush","loadedAt":700000000,"status":{"loaded":{}},"frames":[],
          "aKeyFromTheFuture":true}]
        """.utf8).write(to: shelf.indexURL)
        XCTAssertEqual(shelf.store().rolls.map(\.id), [id])
        XCTAssertTrue(try unreadableCopies(shelf).isEmpty)
    }

    @MainActor
    func test_noIndexIsAnEmptyShelf() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        XCTAssertTrue(store.rolls.isEmpty)
        XCTAssertNil(store.currentRoll)
    }
}

// MARK: - The honest-mode ritual

final class RollLifecycleTests: XCTestCase {

    @MainActor
    func test_loadingARollCreatesItsDirectoryAndRecordsIt() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        let roll = try XCTUnwrap(store.currentRoll)
        XCTAssertEqual(roll.status, .loaded)
        XCTAssertEqual(roll.shotsLeft, 12)
        XCTAssertTrue(shelf.exists(shelf.rollDir(roll.id)))
        XCTAssertEqual(shelf.ledger.stats[.rollsLoaded], 1)
    }

    @MainActor
    func test_aRollWithExposuresCannotBeSwappedOut() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        let first = try XCTUnwrap(store.currentRoll)

        store.loadRoll(stock: panchro, capacity: 36, honest: false, service: .rush)

        XCTAssertEqual(store.rolls.count, 1, "one roll in the camera, always")
        XCTAssertEqual(store.currentRoll?.id, first.id)
        XCTAssertEqual(store.currentRoll?.shotsUsed, 1)
        XCTAssertEqual(shelf.ledger.stats[.rollsLoaded], 1, "a refused load is not a load")
    }

    @MainActor
    func test_anUnshotRollSwapsBackIntoTheFridge() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        let old = try XCTUnwrap(store.currentRoll)

        store.loadRoll(stock: panchro, capacity: 24, honest: false, service: .overnight)

        let new = try XCTUnwrap(store.currentRoll)
        XCTAssertNotEqual(new.id, old.id)
        XCTAssertEqual(new.stockID, "panchro400")
        XCTAssertEqual(store.rolls.count, 1)
        XCTAssertFalse(shelf.exists(shelf.rollDir(old.id)), "the swapped roll leaves no folder")
        XCTAssertEqual(shelf.store().rolls.map(\.id), [new.id], "the swap is persisted")
    }

    @MainActor
    func test_captureWritesTheLatentAndAdvancesTheCounter() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        let heic = Fixtures.heicData()
        let raw = Data("pretend-dng".utf8)

        let afterOne = try XCTUnwrap(store.recordCapture(Capture(data: heic, isRaw: false)))
        let afterTwo = try XCTUnwrap(store.recordCapture(Capture(data: raw, isRaw: true)))

        XCTAssertEqual(afterOne.shotsUsed, 1)
        XCTAssertEqual(afterTwo.frames.map(\.index), [1, 2])
        let dir = shelf.rollDir(afterTwo.id)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("latent-01.heic")), heic)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("latent-02.dng")), raw)
        XCTAssertTrue(afterTwo.frames[1].isRaw)
        XCTAssertEqual(store.currentRoll?.status, .loaded, "not full yet")
        XCTAssertEqual(shelf.ledger.stats[.framesExposed], 2)
    }

    @MainActor
    func test_captureRefusesWithNoRollOrOnAReel() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        XCTAssertNil(store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false)),
                     "no roll, no exposure")
        store.loadRoll(stock: FilmStock.stock(for: "motion8"), capacity: 1, honest: true,
                       service: .rush, reelSeconds: 30)
        XCTAssertNil(store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false)),
                     "reels are motion-only")
        XCTAssertEqual(store.currentRoll?.shotsUsed, 0)
        XCTAssertEqual(shelf.ledger.stats[.framesExposed], 0)
    }

    /// The last frame of an honest roll sends it to the lab for exactly the
    /// service's turnaround, sealed, with the drop-off stamped now.
    @MainActor
    func test_theLastFrameDropsAnHonestRollAtTheLab() throws {
        for service in LabService.allCases {
            let shelf = try Shelf(self)
            let store = shelf.store()
            store.loadRoll(stock: chrome, capacity: 2, honest: true, service: service)
            store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
            let before = Date()
            store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
            let after = Date()

            let roll = try XCTUnwrap(store.rolls.first)
            XCTAssertNil(store.currentRoll, "\(service): the camera is empty again")
            guard case .atLab(let ready) = roll.status else {
                XCTFail("\(service): a full roll goes to the lab"); continue
            }
            XCTAssertGreaterThanOrEqual(ready, before.addingTimeInterval(service.interval))
            XCTAssertLessThanOrEqual(ready, after.addingTimeInterval(service.interval))
            XCTAssertFalse(roll.isReadyToReveal)
            XCTAssertFalse(roll.opened, "sealed until the reveal")
            let dropped = try XCTUnwrap(roll.droppedOffAt)
            XCTAssertTrue((before...after).contains(dropped))
            XCTAssertEqual(store.mailOffRoll?.id, roll.id, "cue the mail-off ritual")
            XCTAssertTrue(store.developingRollIDs.isEmpty, "\(service): nothing develops early")
        }
    }

    func test_labServiceTurnarounds() {
        XCTAssertEqual(LabService.rush.interval, 3_600)
        XCTAssertEqual(LabService.overnight.interval, 43_200)
        XCTAssertEqual(LabService.sendAway.interval, 259_200)
    }

    @MainActor
    func test_rewindingAnEmptyRollPutsItBackInTheFridge() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        let roll = try XCTUnwrap(store.currentRoll)

        store.rewindEarly()

        XCTAssertTrue(store.rolls.isEmpty)
        XCTAssertNil(store.mailOffRoll, "nothing to mail")
        XCTAssertFalse(shelf.exists(shelf.rollDir(roll.id)))
        XCTAssertTrue(shelf.store().rolls.isEmpty, "the removal is persisted")
    }

    @MainActor
    func test_rewindingEarlySurrendersTheUnshotFrames() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 36, honest: true, service: .overnight)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))

        store.rewindEarly()

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertNil(store.currentRoll)
        XCTAssertEqual(roll.shotsUsed, 2)
        XCTAssertFalse(roll.isFull)
        XCTAssertFalse(roll.opened)
        XCTAssertNotNil(roll.droppedOffAt)
        guard case .atLab = roll.status else { return XCTFail("rewound rolls still go in") }
    }

    @MainActor
    func test_rewindWithNoRollDoesNothing() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.rewindEarly()
        XCTAssertTrue(store.rolls.isEmpty)
    }

    func test_carryDaysIsWholeDaysInTheCamera() {
        let loaded = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var roll = Roll(id: UUID(), stockID: "chrome25", capacity: 12, honest: true,
                        audioMode: .silent, service: .rush, loadedAt: loaded,
                        status: .loaded, frames: [])
        XCTAssertNil(roll.carryDays, "never guessed before drop-off")
        roll.droppedOffAt = loaded.addingTimeInterval(3.9 * 86_400)
        XCTAssertEqual(roll.carryDays, 3)
        roll.droppedOffAt = loaded.addingTimeInterval(3_600)
        XCTAssertEqual(roll.carryDays, 0)
        roll.droppedOffAt = loaded.addingTimeInterval(-86_400 * 2)
        XCTAssertEqual(roll.carryDays, 0, "a clock change never makes a negative carry")
    }

    func test_readinessFollowsTheLabClock() {
        var roll = Roll.new(stock: chrome, capacity: 12, honest: true,
                            audioMode: .silent, service: .rush)
        XCTAssertFalse(roll.isReadyToReveal, "a loaded roll is not ready")
        roll.status = .atLab(ready: Date().addingTimeInterval(60))
        XCTAssertFalse(roll.isReadyToReveal)
        roll.status = .atLab(ready: Date().addingTimeInterval(-1))
        XCTAssertTrue(roll.isReadyToReveal)
        roll.status = .developed
        XCTAssertFalse(roll.isReadyToReveal, "developed rolls are past revealing")
    }

    @MainActor
    func test_aReelFillsBySecondsNotFrames() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: FilmStock.stock(for: "motion8"), capacity: 99, honest: true,
                       audioMode: .vinyl, service: .sendAway, reelSeconds: 3)
        let scratch = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: scratch) }

        let scene1 = scratch.appendingPathComponent("a.mov")
        try Data("scene one".utf8).write(to: scene1)
        let roll1 = try XCTUnwrap(store.recordVideo(from: scene1, duration: 1.5))
        XCTAssertFalse(shelf.exists(scene1), "the scene is moved, not copied")
        let latent = shelf.rollDir(roll1.id).appendingPathComponent("latent-01.mov")
        XCTAssertEqual(try Data(contentsOf: latent), Data("scene one".utf8))
        XCTAssertTrue(roll1.frames[0].isVideo)
        XCTAssertEqual(roll1.remainingSeconds, 1.5, accuracy: 0.0001)
        XCTAssertFalse(roll1.isFull)
        XCTAssertEqual(store.currentRoll?.id, roll1.id)

        // 0.6 s left after this — under a second is a spent reel.
        let scene2 = scratch.appendingPathComponent("b.mov")
        try Data("scene two".utf8).write(to: scene2)
        let roll2 = try XCTUnwrap(store.recordVideo(from: scene2, duration: 0.9))
        XCTAssertTrue(roll2.isFull)
        XCTAssertNil(store.currentRoll, "a spent reel goes to the lab")
        guard case .atLab = try XCTUnwrap(store.rolls.first).status else {
            return XCTFail("spent reel not dropped off")
        }
        XCTAssertEqual(shelf.ledger.stats[.framesExposed], 2)
    }

    @MainActor
    func test_recordVideoRefusesWithoutARollOrAMissingFile() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mov")
        XCTAssertNil(store.recordVideo(from: missing, duration: 1))
        store.loadRoll(stock: FilmStock.stock(for: "motion8"), capacity: 1, honest: true,
                       service: .rush, reelSeconds: 10)
        XCTAssertNil(store.recordVideo(from: missing, duration: 1),
                     "a scene that never hit the disk is not an exposure")
        XCTAssertEqual(store.currentRoll?.shotsUsed, 0)
    }
}

// MARK: - Auto-reload

final class AutoReloadTests: XCTestCase {

    @MainActor
    func test_autoReloadLoadsTheRememberedRoll() throws {
        let shelf = try Shelf(self)
        let first = shelf.store()
        first.loadRoll(stock: FilmStock.stock(for: "motion8"), capacity: 7, honest: true,
                       audioMode: .vinyl, service: .sendAway, reelSeconds: 180)
        // Shoot nothing; empty the camera.
        first.rewindEarly()
        shelf.defaults.set(true, forKey: "autoReloadEnabled")

        let store = shelf.store()
        XCTAssertNil(store.currentRoll)
        store.autoReloadIfWanted()

        let roll = try XCTUnwrap(store.currentRoll)
        XCTAssertEqual(roll.stockID, "motion8")
        XCTAssertEqual(roll.capacity, 7)
        XCTAssertTrue(roll.honest)
        XCTAssertEqual(roll.audioMode, .vinyl)
        XCTAssertEqual(roll.service, .sendAway)
        XCTAssertEqual(roll.reelSeconds, 180)
    }

    @MainActor
    func test_aStillsLoadForgetsAnEarlierReelLength() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: FilmStock.stock(for: "motion8"), capacity: 1, honest: true,
                       service: .rush, reelSeconds: 60)
        store.loadRoll(stock: chrome, capacity: 24, honest: false, service: .overnight)
        store.rewindEarly()
        shelf.defaults.set(true, forKey: "autoReloadEnabled")

        store.autoReloadIfWanted()

        let roll = try XCTUnwrap(store.currentRoll)
        XCTAssertEqual(roll.stockID, "chrome25")
        XCTAssertNil(roll.reelSeconds, "a stale reel length must not turn stills into a reel")
        XCTAssertFalse(roll.honest)
        XCTAssertEqual(roll.capacity, 24)
    }

    @MainActor
    func test_autoReloadIsOffByDefault() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.loadRoll(stock: chrome, capacity: 12, honest: true, service: .rush)
        store.rewindEarly()
        store.autoReloadIfWanted()
        XCTAssertNil(store.currentRoll)
    }

    @MainActor
    func test_autoReloadNeedsAMemoryAndAnEmptyCamera() throws {
        let shelf = try Shelf(self)
        shelf.defaults.set(true, forKey: "autoReloadEnabled")
        let store = shelf.store()
        store.autoReloadIfWanted()
        XCTAssertNil(store.currentRoll, "no lastLoad, no roll")

        shelf.defaults.set("discontinued-stock", forKey: "lastLoad.stockID")
        shelf.defaults.set("silent", forKey: "lastLoad.audio")
        shelf.defaults.set("rush", forKey: "lastLoad.service")
        store.autoReloadIfWanted()
        XCTAssertNil(store.currentRoll, "an unknown stock is not guessed at")

        store.loadRoll(stock: panchro, capacity: 12, honest: true, service: .rush)
        let loaded = store.currentRoll?.id
        store.autoReloadIfWanted()
        XCTAssertEqual(store.currentRoll?.id, loaded, "never replaces a loaded roll")
        XCTAssertEqual(store.rolls.count, 1)
    }
}

// MARK: - Deletion and the envelope

final class DeletionTests: XCTestCase {

    /// A developed roll with `count` stills (and latents still beside them).
    @MainActor
    private func developedRoll(in shelf: Shelf, store: RollStore, count: Int) throws -> Roll {
        var roll = Roll.new(stock: chrome, capacity: count, honest: false,
                            audioMode: .silent, service: .rush)
        roll.status = .developed
        roll.frames = (1...count).map { Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false) }
        try FileManager.default.createDirectory(at: shelf.rollDir(roll.id),
                                                withIntermediateDirectories: true)
        for frame in roll.frames {
            try Fixtures.heicData().write(to: store.frameURL(roll, index: frame.index))
            try Fixtures.heicData().write(to: store.latentURL(roll, frame: frame))
        }
        store.adopt(roll)
        return roll
    }

    @MainActor
    func test_deletingAFrameRemovesItsFiles() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let roll = try developedRoll(in: shelf, store: store, count: 3)
        let doomed = roll.frames[1]

        store.deleteFrame(rollID: roll.id, frameID: doomed.id, alsoLibrary: false)

        XCTAssertFalse(shelf.exists(store.frameURL(roll, index: 2)))
        XCTAssertFalse(shelf.exists(store.latentURL(roll, frame: doomed)))
        XCTAssertTrue(shelf.exists(store.frameURL(roll, index: 1)), "neighbours untouched")
        XCTAssertTrue(shelf.exists(store.frameURL(roll, index: 3)))
        XCTAssertEqual(store.rolls.first?.frames.map(\.index), [1, 3])
        XCTAssertEqual(shelf.store().rolls.first?.frames.map(\.index), [1, 3], "persisted")
    }

    @MainActor
    func test_deletingTheLastFrameThrowsAwayTheBox() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let roll = try developedRoll(in: shelf, store: store, count: 1)

        store.deleteFrame(rollID: roll.id, frameID: roll.frames[0].id, alsoLibrary: false)

        XCTAssertTrue(store.rolls.isEmpty)
        XCTAssertFalse(shelf.exists(shelf.rollDir(roll.id)))
        XCTAssertTrue(shelf.store().rolls.isEmpty, "persisted")
    }

    @MainActor
    func test_deletingARollRemovesItsFolderAndEntryButNotItsHistory() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let keep = try developedRoll(in: shelf, store: store, count: 2)
        let toss = try developedRoll(in: shelf, store: store, count: 2)
        shelf.ledger.fileOnce(roll: toss.id, .rollDeveloped(.init(
            stockID: toss.stockID, frames: 2, honest: false, shotToTheEnd: true,
            service: .rush, isReel: false, carryDays: 0)))
        let statsBefore = shelf.ledger.stats

        store.deleteRoll(rollID: toss.id, alsoLibrary: false)

        XCTAssertEqual(store.rolls.map(\.id), [keep.id])
        XCTAssertFalse(shelf.exists(shelf.rollDir(toss.id)))
        XCTAssertTrue(shelf.exists(shelf.rollDir(keep.id)))
        XCTAssertEqual(shelf.store().rolls.map(\.id), [keep.id], "persisted")
        XCTAssertEqual(shelf.ledger.stats, statsBefore, "deleting a box never rewrites the ledger")
    }

    @MainActor
    func test_deletingUnknownIDsIsHarmless() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let roll = try developedRoll(in: shelf, store: store, count: 1)
        store.deleteFrame(rollID: roll.id, frameID: UUID(), alsoLibrary: false)
        store.deleteFrame(rollID: UUID(), frameID: roll.frames[0].id, alsoLibrary: false)
        store.deleteRoll(rollID: UUID(), alsoLibrary: false)
        XCTAssertEqual(store.rolls.first?.frames.count, 1)
        XCTAssertTrue(shelf.exists(store.frameURL(roll, index: 1)))
    }

    @MainActor
    func test_openingTheEnvelopeIsPersisted() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = try developedRoll(in: shelf, store: store, count: 1)
        roll.opened = false
        store.adopt(roll)
        XCTAssertEqual(store.rolls.first?.opened, false)

        store.markOpened(roll)

        XCTAssertEqual(store.rolls.first?.opened, true)
        XCTAssertEqual(shelf.store().rolls.first?.opened, true)
    }

    @MainActor
    func test_fridgeShowsOnlyDevelopedStills() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        var roll = try developedRoll(in: shelf, store: store, count: 2)
        roll.frames.append(Frame(id: UUID(), index: 3, capturedAt: Date(), isRaw: false,
                                 isVideo: true, duration: 2))
        store.adopt(roll)
        store.loadRoll(stock: panchro, capacity: 12, honest: true, service: .rush)
        store.recordCapture(Capture(data: Fixtures.heicData(), isRaw: false))

        let worthy = store.fridgeWorthyFrames
        XCTAssertEqual(worthy.count, 2)
        XCTAssertTrue(worthy.allSatisfy { $0.roll.id == roll.id && !$0.frame.isVideo })
    }
}

// MARK: - The darkroom

final class LabRollTests: XCTestCase {

    @MainActor
    func test_handDevelopedPrintsArriveAsASealedRoll() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        let prints = [Fixtures.heicData(width: 40, height: 30), Fixtures.jpegData()]

        store.addLabRoll(Roll.labRoll(stock: panchro, prints: 2),
                         prints: [1: prints[0], 2: prints[1]])

        let roll = try XCTUnwrap(store.rolls.first)
        XCTAssertTrue(roll.handDeveloped)
        XCTAssertEqual(roll.status, .developed)
        XCTAssertFalse(roll.opened, "arrives in its envelope")
        XCTAssertNotNil(roll.receivedAt)
        XCTAssertEqual(roll.stockID, "panchro400")
        XCTAssertEqual(roll.capacity, 2)
        XCTAssertEqual(roll.frames.map(\.index), [1, 2])
        XCTAssertEqual(try Data(contentsOf: store.frameURL(roll, index: 1)), prints[0])
        XCTAssertEqual(try Data(contentsOf: store.frameURL(roll, index: 2)), prints[1])
        XCTAssertEqual(shelf.ledger.stats[.handDevelopedRolls], 1)
        XCTAssertEqual(shelf.ledger.stats[.framesDeveloped], 2)
        XCTAssertTrue(shelf.ledger.stats.stocksDeveloped.contains("panchro400"))
        XCTAssertNil(store.currentRoll, "the darkroom never touches the camera")
    }

    @MainActor
    func test_anEmptyTrayMakesNoRoll() throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.addLabRoll(Roll.labRoll(stock: panchro, prints: 0), prints: [:])
        store.addLabRoll(Roll.labRoll(stock: panchro, prints: 2), prints: [:])
        XCTAssertTrue(store.rolls.isEmpty)
        XCTAssertEqual(shelf.ledger.stats[.handDevelopedRolls], 0)
        XCTAssertEqual(store.rollsDeveloped, 0)
    }
}

// MARK: - Raw JSON

final class RawJSONTests: XCTestCase {

    private func split(_ text: String) -> [String]? {
        RawJSON.arrayElements(of: Data(text.utf8))?.map { String(decoding: $0, as: UTF8.self) }
    }

    func test_elementsAreSplitAtTheTopLevelOnly() {
        XCTAssertEqual(split(#"[{"a":[1,2,{"b":"]"}]}, "x,y", 3 , null,[[]]]"#),
                       [#"{"a":[1,2,{"b":"]"}]}"#, #""x,y""#, "3", "null", "[[]]"])
    }

    func test_escapedQuotesAndWhitespaceDoNotConfuseIt() {
        XCTAssertEqual(split("\n [ \"a\\\"],{\" ,\t{ \"k\" : \"\\\\\" }\n ]\n"),
                       ["\"a\\\"],{\"", "{ \"k\" : \"\\\\\" }"])
    }

    func test_emptyAndNonArrays() {
        XCTAssertEqual(split("[]"), [])
        XCTAssertEqual(split(" [ ] "), [])
        XCTAssertNil(split("{ not json"))
        XCTAssertNil(split(#"{"a":1}"#))
        XCTAssertNil(split("[1,2"))
    }

    func test_joiningRoundTrips() throws {
        let original = #"[{"a":1},"two",[3]]"#
        let elements = try XCTUnwrap(RawJSON.arrayElements(of: Data(original.utf8)))
        XCTAssertEqual(String(decoding: RawJSON.array(of: elements), as: UTF8.self), original)
        XCTAssertEqual(RawJSON.array(of: []), Data("[]".utf8))
    }

    func test_aRollIDIsReadFromTheRawObject() {
        let id = UUID()
        XCTAssertEqual(RawJSON(Data(#"{"id":"\#(id.uuidString)","x":1}"#.utf8)).rollID, id)
        XCTAssertNil(RawJSON(Data(#"{"id":7}"#.utf8)).rollID)
        XCTAssertNil(RawJSON(Data("[1]".utf8)).rollID)
    }
}
