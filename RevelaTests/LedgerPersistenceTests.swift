import XCTest
@testable import Revela

/// The ledger is a lifetime record: it must survive a relaunch exactly,
/// shrug off a damaged file, and keep its filed-roll memory across launches
/// (or crash repair would count a roll twice after a restart).
final class LedgerPersistenceTests: XCTestCase {

    private func bookURL() throws -> URL {
        let dir = try Fixtures.tempDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir.appendingPathComponent("ledger.json")
    }

    private let record = LedgerEvent.RollRecord(stockID: "chrome25", frames: 12, honest: true,
                                                shotToTheEnd: true, service: .sendAway,
                                                isReel: false, carryDays: 4)

    @MainActor
    func test_theBookSurvivesARelaunch() throws {
        let url = try bookURL()
        let rollID = UUID()
        let first = Ledger(fileURL: url)
        first.fileOnce(roll: rollID, .rollDeveloped(record))
        first.record(.trayAgitatedInFull)
        first.record(.petsRegistered(total: 3))
        XCTAssertFalse(first.stamps.isEmpty, "a developed roll earns at least one stamp")

        let second = Ledger(fileURL: url)
        XCTAssertEqual(second.stats, first.stats)
        XCTAssertEqual(second.stamps, first.stamps, "stamps keep their original dates")
        XCTAssertEqual(second.stats.opened, first.stats.opened, "the cover date never moves")
        XCTAssertEqual(second.stats[.longestCarryDays], 4)
        XCTAssertTrue(second.stats.stocksDeveloped.contains("chrome25"))

        // The filed-roll memory came back too: a post-relaunch repair of the
        // same roll is not counted again.
        second.fileOnce(roll: rollID, .rollDeveloped(record))
        XCTAssertEqual(second.stats[.rollsDeveloped], 1)
        XCTAssertEqual(second.stats[.framesDeveloped], 12)
    }

    @MainActor
    func test_aDamagedBookOpensFreshWithoutCrashing() throws {
        let url = try bookURL()
        try Data("{\"stats\": [[[".utf8).write(to: url)
        let ledger = Ledger(fileURL: url)
        XCTAssertEqual(ledger.stats[.rollsDeveloped], 0)
        XCTAssertTrue(ledger.stamps.isEmpty)
        XCTAssertNotNil(ledger.stats.opened, "a fresh book still gets a cover date")
        ledger.record(.rollLoaded)
        XCTAssertEqual(Ledger(fileURL: url).stats[.rollsLoaded], 1, "and it writes over the damage")
    }

    @MainActor
    func test_aBookFromBeforeFiledRollsStillLoads() throws {
        let url = try bookURL()
        // Pre-1.1 books had no filedRolls key.
        var stats = LedgerStats()
        stats.bump(.rollsDeveloped, by: 2)
        struct OldBook: Codable { var stats: LedgerStats; var stamps: [String: Date] }
        try JSONEncoder().encode(OldBook(stats: stats, stamps: ["first-light": Date()])).write(to: url)

        let ledger = Ledger(fileURL: url)
        XCTAssertEqual(ledger.stats[.rollsDeveloped], 2)
        XCTAssertNotNil(ledger.stamps["first-light"])
    }

    @MainActor
    func test_anInMemoryBookNeverTouchesDisk() throws {
        let url = try bookURL()
        let ledger = Ledger(loadingFromDisk: false, fileURL: url)
        ledger.record(.rollLoaded)
        ledger.fileOnce(roll: UUID(), .rollDeveloped(record))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    @MainActor
    func test_aFreshStampIsAnnouncedButSeedingIsQuiet() throws {
        let live = Ledger(loadingFromDisk: false)
        live.record(.rollDeveloped(record))
        XCTAssertNotNil(live.freshStamp, "a new stamp slides onto the screen")

        let seeded = Ledger(loadingFromDisk: false)
        var roll = Roll.new(stock: FilmStock.catalog[0], capacity: 1, honest: false,
                            audioMode: .silent, service: .rush)
        roll.status = .developed
        roll.frames = [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)]
        seeded.seedFromExistingShelf([roll], labUnlocked: false, pets: 0)
        XCTAssertGreaterThan(seeded.earnedCount, 0)
        XCTAssertNil(seeded.freshStamp, "no parade of cards on the first launch after an update")

        // The seeded roll is filed: the crash-repair pass can't count it again.
        seeded.fileOnce(roll: roll.id, .rollDeveloped(record))
        XCTAssertEqual(seeded.stats[.rollsDeveloped], 1)
    }
}

/// The fridge's stock catalog and its lookups.
final class FilmCatalogTests: XCTestCase {

    func test_stockIdsAndNamesAreUnique() {
        let ids = FilmStock.catalog.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        let names = FilmStock.catalog.map(\.name)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func test_lookupFindsEveryStockAndFallsBackForUnknownIDs() {
        for stock in FilmStock.catalog {
            XCTAssertEqual(FilmStock.stock(for: stock.id).id, stock.id)
        }
        XCTAssertEqual(FilmStock.stock(for: "nope").id, FilmStock.catalog[0].id,
                       "a roll of a retired stock still opens")
    }

    func test_monochromeStocksAndOnlyThoseHaveAMix() {
        for stock in FilmStock.catalog {
            XCTAssertEqual(stock.kind == .blackAndWhite, stock.bwMix != nil, stock.id)
            if let mix = stock.bwMix {
                XCTAssertEqual(mix.r + mix.g + mix.b, 1, accuracy: 0.001,
                               "\(stock.id): panchromatic weights keep white white")
            }
        }
    }

    func test_motionEightIsTheCineStockTheLedgerCounts() {
        // Ledger's Super 8 tally is keyed on this id.
        XCTAssertEqual(FilmStock.stock(for: "motion8").kind, .cine)
    }

    func test_recipesStayInRange() {
        for s in FilmStock.catalog {
            for v in [s.bloom, s.grainAmount, s.halation, s.vignette, s.sCurve] {
                XCTAssertTrue((0...1).contains(v), "\(s.id): \(v)")
            }
            XCTAssertTrue((-1...1).contains(s.toe), s.id)
            XCTAssertGreaterThan(s.iso, 0)
            XCTAssertEqual(s.swatch.count, 3, "\(s.id): fridge swatch has three bands")
        }
    }

    func test_audioModesAndServicesHaveLabels() {
        XCTAssertEqual(AudioMode.allCases.map(\.rawValue), ["silent", "vinyl"])
        XCTAssertEqual(LabService.allCases.map(\.rawValue), ["rush", "overnight", "sendAway"],
                       "raw values are persisted in rolls.json and lastLoad.service")
        for s in LabService.allCases { XCTAssertFalse(s.label.isEmpty) }
    }
}
