import Foundation

/// The entries in the darkroom ledger.
///
/// The design constraint here is that **an unattainable achievement should be
/// hard to write down.** So an achievement's rule is not a free-form closure —
/// it is a `Requirement`, built from a small vocabulary, and every case of that
/// vocabulary is required to supply both:
///
///   - `isMet(by:)` — has it happened?
///   - `witness(in:)` — the ledger that makes it happen.
///
/// The witness is what makes attainability checkable. `LedgerTests`
/// (`test_everyAchievementIsAttainable`) walks the whole catalog, builds each
/// achievement's witness from an empty ledger, and asserts the rule then fires.
/// You cannot express "reach 100 on a tally nothing writes" without the test
/// noticing, because a companion test proves every tally a requirement names is
/// actually raised by a real `LedgerEvent`.

// MARK: - The vocabulary

indirect enum Requirement: Sendable {
    /// A tally reaches a number.
    case atLeast(Tally, Int)
    /// Every stock in the fridge has been shot and developed.
    case everyStock
    /// All of these.
    case all([Requirement])

    func isMet(by stats: LedgerStats) -> Bool {
        switch self {
        case .atLeast(let tally, let target):
            return stats[tally] >= target
        case .everyStock:
            return FilmStock.catalog.allSatisfy { stats.stocksDeveloped.contains($0.id) }
        case .all(let parts):
            return parts.allSatisfy { $0.isMet(by: stats) }
        }
    }

    /// Build the ledger that satisfies this requirement. Every case must be
    /// able to do this — that is the structural guarantee of attainability.
    func witness(in stats: inout LedgerStats) {
        switch self {
        case .atLeast(let tally, let target):
            stats.raise(tally, to: target)
        case .everyStock:
            for stock in FilmStock.catalog { stats.note(stock: stock.id) }
        case .all(let parts):
            for part in parts { part.witness(in: &stats) }
        }
    }

    /// 0…1 — how far along, for the ones worth showing progress on.
    func progress(in stats: LedgerStats) -> Double {
        switch self {
        case .atLeast(let tally, let target):
            guard target > 0 else { return 1 }
            return min(1, Double(stats[tally]) / Double(target))
        case .everyStock:
            let have = FilmStock.catalog.filter { stats.stocksDeveloped.contains($0.id) }.count
            return min(1, Double(have) / Double(max(1, FilmStock.catalog.count)))
        case .all(let parts):
            return parts.map { $0.progress(in: stats) }.min() ?? 1
        }
    }

    /// "3 / 10" — shown under an unearned entry, when it means something.
    func standing(in stats: LedgerStats) -> String? {
        switch self {
        case .atLeast(let tally, let target):
            guard target > 1 else { return nil }
            return "\(min(stats[tally], target)) / \(target)"
        case .everyStock:
            let have = FilmStock.catalog.filter { stats.stocksDeveloped.contains($0.id) }.count
            return "\(have) / \(FilmStock.catalog.count)"
        case .all(let parts):
            return parts.compactMap { $0.standing(in: stats) }.first
        }
    }

    /// Every tally this requirement leans on — the tests use it to prove
    /// nothing depends on a number the app never writes.
    var talliesUsed: Set<Tally> {
        switch self {
        case .atLeast(let tally, _): return [tally]
        case .everyStock: return []
        case .all(let parts): return parts.reduce(into: Set<Tally>()) { $0.formUnion($1.talliesUsed) }
        }
    }
}

// MARK: - An entry

struct Achievement: Identifiable, Sendable {
    /// Stable across releases — it keys the stamp on disk. Never renumber.
    let id: String
    /// The line the ledger is filed under.
    let title: String
    /// What it says once it's stamped.
    let line: String
    /// The pencil note underneath, before it is.
    let hint: String
    let requirement: Requirement

    func progress(in stats: LedgerStats) -> Double { requirement.progress(in: stats) }
    func standing(in stats: LedgerStats) -> String? { requirement.standing(in: stats) }
}

extension Achievement {
    /// Sixteen entries. Patience and restraint are what get written down;
    /// nothing here rewards volume, speed, or shooting carelessly to farm a
    /// number — and nothing is competitive, because there is nobody to
    /// compete with and that is the point.
    static let catalog: [Achievement] = [
        Achievement(
            id: "first-light",
            title: "First Light",
            line: "Your first roll came back.",
            hint: "Shoot a roll and let the lab finish it.",
            requirement: .atLeast(.rollsDeveloped, 1)),

        Achievement(
            id: "the-covenant",
            title: "The Covenant",
            line: "You shot an honest roll to the last frame. No rewinding.",
            hint: "Load an honest roll and use every exposure on it.",
            requirement: .atLeast(.honestRollsShotToTheEnd, 1)),

        Achievement(
            id: "patience-developed",
            title: "Patience, Developed",
            line: "You sent a roll away and waited three real days.",
            hint: "Choose send-away service on an honest roll, then wait.",
            requirement: .atLeast(.sendAwayRollsDeveloped, 1)),

        Achievement(
            id: "no-peeking",
            title: "No Peeking",
            line: "Ten honest rolls, finished.",
            hint: "Ten rolls loaded honestly and seen through.",
            requirement: .atLeast(.honestRollsDeveloped, 10)),

        Achievement(
            id: "twelve-boxes",
            title: "Twelve Boxes",
            line: "You've shot every stock in the fridge.",
            hint: "Develop at least one roll of every box on the shelf.",
            requirement: .everyStock),

        Achievement(
            id: "cold-storage",
            title: "Cold Storage",
            line: "A roll sat loaded in the camera for thirty days before you finished it.",
            hint: "Carry one roll for a month before dropping it off.",
            requirement: .atLeast(.longestCarryDays, 30)),

        Achievement(
            id: "the-long-hall",
            title: "The Long Hall",
            line: "The darkroom opened at the end of the corridor.",
            hint: "Keep bringing rolls home and the door down the hall opens.",
            requirement: .atLeast(.darkroomDoorOpened, 1)),

        Achievement(
            id: "safelight",
            title: "Safelight",
            line: "You developed your own photographs by hand.",
            hint: "Hand pictures to the darkroom and develop them yourself.",
            requirement: .atLeast(.handDevelopedRolls, 1)),

        Achievement(
            id: "agitator",
            title: "Agitator",
            line: "You agitated a tray to a full, honest hundred percent.",
            hint: "Work the developer tray all the way round, by hand.",
            requirement: .atLeast(.fullAgitations, 1)),

        Achievement(
            id: "twenty-four-a-second",
            title: "Twenty-Four a Second",
            line: "You shot a motion reel and developed it.",
            hint: "Load a cine stock and run the reel out.",
            requirement: .atLeast(.reelsDeveloped, 1)),

        Achievement(
            id: "super-eight",
            title: "Super 8",
            line: "You loaded Motion 8 '65 and shot it at eighteen frames a second.",
            hint: "One reel of Motion 8 '65, developed.",
            requirement: .atLeast(.motionEightReelsDeveloped, 1)),

        Achievement(
            id: "projectionist",
            title: "Projectionist",
            line: "You ran a projector night from the first slide to the last.",
            hint: "Take a box to the projector and see every slide.",
            requirement: .atLeast(.projectorRunsCompleted, 1)),

        Achievement(
            id: "second-screen",
            title: "Second Screen",
            line: "A finished roll played to a television.",
            hint: "Mirror projector night to a screen in the room.",
            requirement: .atLeast(.televisionNights, 1)),

        Achievement(
            id: "contact-sheet",
            title: "Contact Sheet",
            line: "A hundred frames developed.",
            hint: "One hundred frames, however long it takes.",
            requirement: .atLeast(.framesDeveloped, 100)),

        Achievement(
            id: "the-archive",
            title: "The Archive",
            line: "Five hundred frames developed.",
            hint: "Five hundred frames. This is a long one.",
            requirement: .atLeast(.framesDeveloped, 500)),

        Achievement(
            id: "good-dog",
            title: "Good Dog",
            line: "Someone moved in.",
            hint: "Develop a roll and the studio gains a resident.",
            requirement: .atLeast(.petsRegistered, 1)),
    ]
}
