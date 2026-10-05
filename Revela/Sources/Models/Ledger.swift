import Foundation
import SwiftUI

/// The darkroom ledger: the only lifetime record Revela keeps.
///
/// Everything else in the app is *current inventory* — `store.rolls` is what
/// is on the shelf right now, so deleting a box takes its frames with it.
/// A lifetime record has to survive that, so it lives apart, in
/// `Documents/ledger.json`, alongside `rolls.json`.
///
/// Three rules hold this file together:
///
/// 1. **It only ever goes up.** There is deliberately no API on `LedgerStats`
///    that can lower a tally — `bump`, `raise` and `note` are the whole
///    surface, and `raise` takes a maximum. Deleting a roll cannot rewrite
///    history because nothing can.
/// 2. **It never leaves the device.** No network, no analytics, no Game
///    Center, no iCloud. A ledger is a book on a shelf in one room.
/// 3. **It never invents a past.** Existing users are seeded once, from what
///    is genuinely derivable off the rolls still on the shelf (see
///    `seedFromExistingShelf`). Anything that was never written down starts
///    at zero, honestly.

// MARK: - Tallies

/// Every lifetime number the ledger keeps. Monotonic, all of them.
enum Tally: String, CaseIterable, Codable, Sendable {
    /// Rolls that came back from the lab, ever.
    case rollsDeveloped
    /// Frames that came back developed, ever.
    case framesDeveloped
    /// Honest rolls (no take-backs) that came back.
    case honestRollsDeveloped
    /// Honest rolls carried all the way to the last frame — never rewound.
    case honestRollsShotToTheEnd
    /// Honest rolls sent away on the three-day service and waited out.
    case sendAwayRollsDeveloped
    /// Motion reels developed.
    case reelsDeveloped
    /// Motion 8 '65 reels developed.
    case motionEightReelsDeveloped
    /// Rolls born in the darkroom — outside negatives developed by hand.
    case handDevelopedRolls
    /// Trays agitated the whole honest way to 100% by hand.
    case fullAgitations
    /// The longest a roll ever rode in the camera before drop-off, in days.
    case longestCarryDays
    /// Projector nights run from the first slide of a box to the last.
    case projectorRunsCompleted
    /// Nights a finished roll played to a television.
    case televisionNights
    /// Animals registered to the household.
    case petsRegistered
    /// Latch: the darkroom appeared at the end of the hall.
    case darkroomDoorOpened
    /// Rolls loaded into the camera, ever.
    case rollsLoaded
    /// Exposures made, ever — whether or not they were ever developed.
    case framesExposed

    /// How the number reads on the ledger page.
    var caption: String {
        switch self {
        case .rollsDeveloped: return "rolls developed"
        case .framesDeveloped: return "frames developed"
        case .honestRollsDeveloped: return "honest rolls"
        case .honestRollsShotToTheEnd: return "rolls shot to the end"
        case .sendAwayRollsDeveloped: return "sent away and waited out"
        case .reelsDeveloped: return "motion reels"
        case .motionEightReelsDeveloped: return "Super 8 reels"
        case .handDevelopedRolls: return "developed by hand"
        case .fullAgitations: return "trays agitated in full"
        case .longestCarryDays: return "longest carry, in days"
        case .projectorRunsCompleted: return "projector nights"
        case .televisionNights: return "nights on a television"
        case .petsRegistered: return "animals registered"
        case .darkroomDoorOpened: return "the darkroom, found"
        case .rollsLoaded: return "rolls loaded"
        case .framesExposed: return "exposures made"
        }
    }
}

// MARK: - The record itself

/// The stored numbers. Deliberately write-only-upward: there is no setter,
/// no decrement, no `remove`. That is the entire safety property.
struct LedgerStats: Codable, Equatable, Sendable {
    private var counts: [String: Int] = [:]
    /// Every stock ever developed. Insert-only; a deleted box stays counted.
    private(set) var stocksDeveloped: Set<String> = []
    /// When the ledger was opened. Not a stat — a date on the cover.
    var opened: Date?
    /// Whether the one-time seed from the existing shelf has run.
    var seeded = false

    subscript(_ tally: Tally) -> Int { counts[tally.rawValue] ?? 0 }

    /// Add to a tally. Negative amounts are a programming error, not a policy
    /// question — they are clamped to zero rather than allowed through.
    mutating func bump(_ tally: Tally, by amount: Int = 1) {
        guard amount > 0 else { return }
        counts[tally.rawValue] = self[tally] + amount
    }

    /// Raise a tally to at least `value`. Never lowers it.
    mutating func raise(_ tally: Tally, to value: Int) {
        guard value > self[tally] else { return }
        counts[tally.rawValue] = value
    }

    /// Latch a one-shot fact on.
    mutating func latch(_ tally: Tally) { raise(tally, to: 1) }

    /// Note a stock as shot-and-developed. Insert only.
    mutating func note(stock: String) { stocksDeveloped.insert(stock) }
}

// MARK: - Events

/// What the app tells the ledger. Every entry the ledger takes comes through
/// here, which is what makes the wiring testable: a test can sweep
/// `LedgerEvent.everyKind` and prove that nothing ever moves a tally down and
/// that every tally an achievement depends on is actually written by
/// something.
enum LedgerEvent: Sendable {
    /// What a finished roll was, reduced to the facts worth remembering.
    struct RollRecord: Sendable {
        var stockID: String
        var frames: Int
        var honest: Bool
        /// The roll went in with every frame exposed — no early rewind.
        var shotToTheEnd: Bool
        var service: LabService
        var isReel: Bool
        /// How long it rode in the camera before drop-off.
        var carryDays: Int

        init(stockID: String, frames: Int, honest: Bool, shotToTheEnd: Bool,
             service: LabService, isReel: Bool, carryDays: Int) {
            self.stockID = stockID
            self.frames = frames
            self.honest = honest
            self.shotToTheEnd = shotToTheEnd
            self.service = service
            self.isReel = isReel
            self.carryDays = carryDays
        }
    }

    case rollLoaded
    case frameExposed
    case rollDeveloped(RollRecord)
    case handDeveloped(stockID: String, frames: Int)
    case trayAgitatedInFull
    case projectorRunCompleted
    case televisionNight
    case darkroomFound
    case petsRegistered(total: Int)

    func apply(to stats: inout LedgerStats) {
        switch self {
        case .rollLoaded:
            stats.bump(.rollsLoaded)

        case .frameExposed:
            stats.bump(.framesExposed)

        case .rollDeveloped(let roll):
            stats.bump(.rollsDeveloped)
            stats.bump(.framesDeveloped, by: roll.frames)
            stats.note(stock: roll.stockID)
            stats.raise(.longestCarryDays, to: roll.carryDays)
            if roll.honest {
                stats.bump(.honestRollsDeveloped)
                if roll.shotToTheEnd { stats.bump(.honestRollsShotToTheEnd) }
                if roll.service == .sendAway { stats.bump(.sendAwayRollsDeveloped) }
            }
            if roll.isReel {
                stats.bump(.reelsDeveloped)
                if roll.stockID == "motion8" { stats.bump(.motionEightReelsDeveloped) }
            }

        case .handDeveloped(let stockID, let frames):
            stats.bump(.handDevelopedRolls)
            stats.bump(.rollsDeveloped)
            stats.bump(.framesDeveloped, by: frames)
            stats.note(stock: stockID)

        case .trayAgitatedInFull:
            stats.bump(.fullAgitations)

        case .projectorRunCompleted:
            stats.bump(.projectorRunsCompleted)

        case .televisionNight:
            stats.bump(.televisionNights)

        case .darkroomFound:
            stats.latch(.darkroomDoorOpened)

        case .petsRegistered(let total):
            stats.raise(.petsRegistered, to: total)
        }
    }

    /// One representative of every kind of entry the ledger accepts, with
    /// values chosen so each writes everything it is capable of writing.
    /// Used by the tests to sweep the whole surface.
    static var everyKind: [LedgerEvent] {
        [
            .rollLoaded,
            .frameExposed,
            .rollDeveloped(RollRecord(stockID: "motion8", frames: 36, honest: true,
                                      shotToTheEnd: true, service: .sendAway,
                                      isReel: true, carryDays: 30)),
            .handDeveloped(stockID: "chrome25", frames: 3),
            .trayAgitatedInFull,
            .projectorRunCompleted,
            .televisionNight,
            .darkroomFound,
            .petsRegistered(total: 1),
        ]
    }
}

// MARK: - The book on the shelf

/// Keeps the ledger, on disk, on this device, and nowhere else.
@MainActor
final class Ledger: ObservableObject {
    static let shared: Ledger = {
        #if DEBUG
        // The UI tests keep an in-memory book: a test run never reads or
        // writes the real ledger.json.
        if UITestMode.isOn { return Ledger(loadingFromDisk: false) }
        #endif
        return Ledger()
    }()

    @Published private(set) var stats = LedgerStats()
    /// Achievements earned, keyed by id, with the day they were stamped.
    @Published private(set) var stamps: [String: Date] = [:]
    /// The most recent unlock, for the card that slides onto the screen.
    @Published var freshStamp: Achievement?

    private let fm = FileManager.default
    /// Nil = Documents/ledger.json (always, in the app); tests point it at
    /// a temp file to prove the book survives a relaunch.
    private let fileURL: URL?
    private var url: URL {
        fileURL ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ledger.json")
    }

    /// Rolls already written into the book. The crash-repair pass in
    /// `RollStore.developIfReady()` can send an already-developed roll back
    /// through the developer; without this it would be counted twice.
    private var filedRolls: Set<String> = []

    private struct Book: Codable {
        var stats: LedgerStats
        var stamps: [String: Date]
        var filedRolls: Set<String>?
    }

    /// Off for the in-memory books the tests keep, so a test run never
    /// touches — or is coloured by — a real ledger on disk.
    private let persists: Bool

    init(loadingFromDisk: Bool = true, fileURL: URL? = nil) {
        persists = loadingFromDisk
        self.fileURL = fileURL
        guard loadingFromDisk else { return }
        if let data = try? Data(contentsOf: url),
           let book = try? JSONDecoder().decode(Book.self, from: data) {
            stats = book.stats
            stamps = book.stamps
            filedRolls = book.filedRolls ?? []
        }
        if stats.opened == nil { stats.opened = Date() }
    }

    private func save() {
        guard persists else { return }
        let book = Book(stats: stats, stamps: stamps, filedRolls: filedRolls)
        guard let data = try? JSONEncoder().encode(book) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// File a roll exactly once, however many times the developer runs over
    /// it. Deleting the roll afterwards does not un-file it — that is the
    /// whole reason the ledger exists.
    func fileOnce(roll id: UUID, _ event: LedgerEvent) {
        guard !filedRolls.contains(id.uuidString) else { return }
        filedRolls.insert(id.uuidString)
        record(event)
        save()
    }

    /// Take an entry. Restamps anything that just came true.
    func record(_ event: LedgerEvent) {
        var next = stats
        event.apply(to: &next)
        guard next != stats else { return }
        stats = next
        restamp()
        save()
    }

    /// Award anything newly earned. Idempotent; a stamp is never lifted.
    private func restamp() {
        for achievement in Achievement.catalog
        where stamps[achievement.id] == nil && achievement.requirement.isMet(by: stats) {
            stamps[achievement.id] = Date()
            freshStamp = achievement
        }
    }

    func isEarned(_ achievement: Achievement) -> Bool { stamps[achievement.id] != nil }
    func earnedOn(_ achievement: Achievement) -> Date? { stamps[achievement.id] }

    var earnedCount: Int { Achievement.catalog.filter { isEarned($0) }.count }

    // MARK: - Migration

    /// The one-time seed for anyone who was already using Revela before the
    /// ledger existed.
    ///
    /// Their real history is gone — it was never written down. So this reads
    /// only what is *still true and still on the shelf*: the boxes sitting
    /// there right now. That is a floor, never an invention. Anything that
    /// left no trace (agitations, projector nights, rolls already deleted)
    /// starts at zero, and the ledger page says so.
    func seedFromExistingShelf(_ rolls: [Roll], labUnlocked: Bool, pets: Int) {
        guard !stats.seeded else { return }
        var next = stats
        for roll in rolls where roll.status == .developed {
            // Nobody stamped a drop-off date before this release, so the
            // carry is genuinely unknown for old boxes. Unknown means zero —
            // not "receivedAt minus loadedAt", which would silently credit
            // the lab's own three-day wait as time in the camera.
            let carryDays = roll.carryDays ?? 0
            filedRolls.insert(roll.id.uuidString)
            LedgerEvent.rollDeveloped(.init(
                stockID: roll.stockID,
                frames: roll.frames.count,
                honest: roll.honest,
                shotToTheEnd: roll.frames.count >= roll.capacity,
                service: roll.service,
                isReel: roll.reelSeconds != nil,
                carryDays: carryDays
            )).apply(to: &next)
            LedgerEvent.rollLoaded.apply(to: &next)
            for _ in 0..<roll.frames.count { LedgerEvent.frameExposed.apply(to: &next) }
        }
        if labUnlocked { LedgerEvent.darkroomFound.apply(to: &next) }
        if pets > 0 { LedgerEvent.petsRegistered(total: pets).apply(to: &next) }
        next.seeded = true
        stats = next
        // Seeded achievements are earned quietly — no parade of cards on
        // the first launch after an update.
        for achievement in Achievement.catalog
        where stamps[achievement.id] == nil && achievement.requirement.isMet(by: stats) {
            stamps[achievement.id] = Date()
        }
        freshStamp = nil
        save()
    }

    #if DEBUG
    /// Dev/screenshot only. Never reachable in a shipping build.
    func stageForScreenshots(_ events: [LedgerEvent]) {
        for event in events { event.apply(to: &stats) }
        restamp()
        freshStamp = nil
    }
    #endif
}
