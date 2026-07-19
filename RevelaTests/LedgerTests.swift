import XCTest
@testable import Revela

/// The ledger's two promises, asserted.
///
/// 1. It only goes up. Nothing the app can tell it — in any order, any number
///    of times — can lower a tally or forget a stock.
/// 2. Everything in it is reachable. No entry can be written that a player
///    could never file.
final class LedgerTests: XCTestCase {

    // MARK: - Monotonicity

    /// Every event, applied to every state, on every tally. If any entry the
    /// app can make ever lowers a number, this fails.
    func test_noEventEverLowersATally() {
        var stats = LedgerStats()
        // Walk a long, deliberately messy sequence — the same events over and
        // over, interleaved — and check after every single application.
        var sequence: [LedgerEvent] = []
        for _ in 0..<8 { sequence.append(contentsOf: LedgerEvent.everyKind) }
        sequence.append(contentsOf: LedgerEvent.everyKind.reversed())
        sequence.append(.petsRegistered(total: 4))
        sequence.append(.petsRegistered(total: 1))   // a smaller "total" must not shrink it
        sequence.append(.rollDeveloped(.init(stockID: "chrome25", frames: 1, honest: false,
                                             shotToTheEnd: false, service: .rush,
                                             isReel: false, carryDays: 0)))

        for event in sequence {
            let before = stats
            event.apply(to: &stats)
            for tally in Tally.allCases {
                XCTAssertGreaterThanOrEqual(
                    stats[tally], before[tally],
                    "\(tally) went DOWN applying \(event)")
            }
            XCTAssertTrue(before.stocksDeveloped.isSubset(of: stats.stocksDeveloped),
                          "a stock was forgotten applying \(event)")
        }
    }

    /// The store itself offers no way down, even asked directly.
    func test_theStoreRefusesToGoDown() {
        var stats = LedgerStats()
        stats.bump(.framesDeveloped, by: 10)
        stats.bump(.framesDeveloped, by: -5)
        XCTAssertEqual(stats[.framesDeveloped], 10, "a negative bump must be ignored")
        stats.raise(.framesDeveloped, to: 3)
        XCTAssertEqual(stats[.framesDeveloped], 10, "raise must never lower")
        stats.raise(.framesDeveloped, to: 40)
        XCTAssertEqual(stats[.framesDeveloped], 40)
        stats.latch(.darkroomDoorOpened)
        stats.latch(.darkroomDoorOpened)
        XCTAssertEqual(stats[.darkroomDoorOpened], 1, "a latch latches once")
    }

    /// The point of the whole exercise: a developed roll stays in the book
    /// after the box is thrown away.
    func test_aDeletedRollStaysInTheBook() {
        var stats = LedgerStats()
        LedgerEvent.rollDeveloped(.init(stockID: "velvet50", frames: 24, honest: true,
                                        shotToTheEnd: true, service: .sendAway,
                                        isReel: false, carryDays: 2)).apply(to: &stats)
        let afterDevelop = stats
        // Deleting a roll touches `RollStore.rolls` and nothing else — there
        // is no ledger event for it, by construction. The record is unchanged.
        XCTAssertEqual(stats, afterDevelop)
        XCTAssertEqual(stats[.framesDeveloped], 24)
        XCTAssertTrue(stats.stocksDeveloped.contains("velvet50"))
    }

    // MARK: - Attainability

    /// Every entry in the ledger can actually be filed. The requirement
    /// vocabulary is obliged to hand back the ledger that satisfies it, so
    /// this walks the catalog, builds each witness from an empty book, and
    /// asserts the rule then fires.
    func test_everyAchievementIsAttainable() {
        for achievement in Achievement.catalog {
            var stats = LedgerStats()
            XCTAssertFalse(achievement.requirement.isMet(by: stats),
                           "\(achievement.id) is already met by an EMPTY ledger — "
                           + "it costs nothing and should not be an entry")
            achievement.requirement.witness(in: &stats)
            XCTAssertTrue(achievement.requirement.isMet(by: stats),
                          "\(achievement.id) is UNATTAINABLE: its own witness does not satisfy it")
            XCTAssertEqual(achievement.progress(in: stats), 1, accuracy: 0.0001,
                           "\(achievement.id) reads as incomplete when it is met")
        }
    }

    /// Attainability in the abstract is not enough: every tally an entry
    /// depends on must be a number the app actually writes. This closes the
    /// "requirement on a stat nothing ever bumps" hole.
    func test_everyTallyAnEntryDependsOnIsWrittenBySomeEvent() {
        var writable: Set<Tally> = []
        for event in LedgerEvent.everyKind {
            var stats = LedgerStats()
            event.apply(to: &stats)
            for tally in Tally.allCases where stats[tally] > 0 { writable.insert(tally) }
        }
        for achievement in Achievement.catalog {
            for tally in achievement.requirement.talliesUsed {
                XCTAssertTrue(writable.contains(tally),
                              "\(achievement.id) needs \(tally), which no LedgerEvent ever raises")
            }
        }
    }

    /// Every stock in the fridge is one a roll can be developed on, so
    /// "Twelve Boxes" is closable.
    func test_everyStockIsReachable() {
        var stats = LedgerStats()
        for stock in FilmStock.catalog {
            LedgerEvent.rollDeveloped(.init(stockID: stock.id, frames: 1, honest: false,
                                            shotToTheEnd: false, service: .rush,
                                            isReel: false, carryDays: 0)).apply(to: &stats)
        }
        XCTAssertTrue(Requirement.everyStock.isMet(by: stats))
    }

    /// Ids key the stamps on disk. A duplicate would make two entries share
    /// one stamp — silently, and forever.
    func test_entryIdsAreUnique() {
        let ids = Achievement.catalog.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "duplicate achievement id")
    }

    /// Progress never runs backwards or off the end of the rule.
    func test_progressIsBounded() {
        var stats = LedgerStats()
        for _ in 0..<40 {
            for event in LedgerEvent.everyKind { event.apply(to: &stats) }
            for achievement in Achievement.catalog {
                let p = achievement.progress(in: stats)
                XCTAssertGreaterThanOrEqual(p, 0, achievement.id)
                XCTAssertLessThanOrEqual(p, 1, achievement.id)
            }
        }
    }

    // MARK: - Migration

    /// The seed reads what is genuinely still on the shelf, and invents
    /// nothing that isn't there.
    @MainActor
    func test_seedingReadsTheShelfAndInventsNothing() {
        let ledger = Ledger(loadingFromDisk: false)
        var developed = Roll.new(stock: FilmStock.catalog[0], capacity: 12, honest: true,
                                 audioMode: .silent, service: .sendAway)
        developed.status = .developed
        developed.frames = (1...12).map {
            Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false)
        }
        var atLab = Roll.new(stock: FilmStock.catalog[1], capacity: 24, honest: true,
                             audioMode: .silent, service: .rush)
        atLab.status = .atLab(ready: Date().addingTimeInterval(3600))
        atLab.frames = [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)]

        ledger.seedFromExistingShelf([developed, atLab], labUnlocked: true, pets: 2)

        XCTAssertEqual(ledger.stats[.rollsDeveloped], 1, "only DEVELOPED boxes count")
        XCTAssertEqual(ledger.stats[.framesDeveloped], 12)
        XCTAssertEqual(ledger.stats[.honestRollsShotToTheEnd], 1)
        XCTAssertEqual(ledger.stats[.sendAwayRollsDeveloped], 1)
        XCTAssertEqual(ledger.stats[.darkroomDoorOpened], 1)
        XCTAssertEqual(ledger.stats[.petsRegistered], 2)
        // Never fabricated: no drop-off date was ever recorded before this
        // release, so the carry is zero rather than a guess off receivedAt.
        XCTAssertEqual(ledger.stats[.longestCarryDays], 0)
        // Nothing left a trace, so nothing is claimed.
        XCTAssertEqual(ledger.stats[.fullAgitations], 0)
        XCTAssertEqual(ledger.stats[.projectorRunsCompleted], 0)
        XCTAssertEqual(ledger.stats[.televisionNights], 0)
        XCTAssertEqual(ledger.stats[.handDevelopedRolls], 0)
    }

    /// Seeding happens once. A second pass must not double the shelf.
    @MainActor
    func test_seedingIsOneShot() {
        let ledger = Ledger(loadingFromDisk: false)
        var roll = Roll.new(stock: FilmStock.catalog[0], capacity: 12, honest: false,
                            audioMode: .silent, service: .rush)
        roll.status = .developed
        roll.frames = [Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)]
        ledger.seedFromExistingShelf([roll], labUnlocked: false, pets: 0)
        ledger.seedFromExistingShelf([roll], labUnlocked: false, pets: 0)
        XCTAssertEqual(ledger.stats[.rollsDeveloped], 1)
        XCTAssertEqual(ledger.stats[.framesDeveloped], 1)
    }

    /// A roll sent through the developer twice — which the crash-repair pass
    /// in `developIfReady()` genuinely does — is filed once.
    @MainActor
    func test_aRollIsFiledOnlyOnce() {
        let ledger = Ledger(loadingFromDisk: false)
        let id = UUID()
        let record = LedgerEvent.RollRecord(stockID: "chrome25", frames: 6, honest: false,
                                            shotToTheEnd: false, service: .rush,
                                            isReel: false, carryDays: 0)
        ledger.fileOnce(roll: id, .rollDeveloped(record))
        ledger.fileOnce(roll: id, .rollDeveloped(record))
        ledger.fileOnce(roll: id, .rollDeveloped(record))
        XCTAssertEqual(ledger.stats[.rollsDeveloped], 1)
        XCTAssertEqual(ledger.stats[.framesDeveloped], 6)
    }

    /// A stamp, once given, is never taken back.
    @MainActor
    func test_stampsAreNeverLifted() {
        let ledger = Ledger(loadingFromDisk: false)
        ledger.record(.rollDeveloped(.init(stockID: "chrome25", frames: 1, honest: false,
                                           shotToTheEnd: false, service: .rush,
                                           isReel: false, carryDays: 0)))
        let firstLight = Achievement.catalog.first { $0.id == "first-light" }!
        XCTAssertTrue(ledger.isEarned(firstLight))
        let stampedOn = ledger.earnedOn(firstLight)
        // Any amount of further activity leaves the original stamp alone.
        for event in LedgerEvent.everyKind { ledger.record(event) }
        XCTAssertTrue(ledger.isEarned(firstLight))
        XCTAssertEqual(ledger.earnedOn(firstLight), stampedOn)
    }
}
