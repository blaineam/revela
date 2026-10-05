import XCTest
@testable import Revela

/// The darkroom door and its night slot (the share-extension inbox).
final class LabRouterTests: XCTestCase {

    @MainActor
    func test_theInboxIsDrainedInOrderAndEmptied() throws {
        let inbox = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: inbox) }
        try Data("second".utf8).write(to: inbox.appendingPathComponent("0002-b.jpg"))
        try Data("first".utf8).write(to: inbox.appendingPathComponent("0001-a.jpg"))
        try Data("third".utf8).write(to: inbox.appendingPathComponent("0003-c.heic"))
        let router = LabRouter(inboxURL: inbox)

        router.drainSharedInbox()

        XCTAssertEqual(router.handedIn.map { String(decoding: $0, as: UTF8.self) },
                       ["first", "second", "third"], "negatives come out in the order they went in")
        XCTAssertTrue(router.isOpen, "a delivery opens the darkroom")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path), [],
                       "the slot is emptied, so nothing is handed in twice")
        router.drainSharedInbox()
        XCTAssertEqual(router.handedIn.count, 3)
    }

    @MainActor
    func test_anEmptyOrMissingInboxDoesNotOpenTheDoor() throws {
        let parent = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let inbox = parent.appendingPathComponent("DarkroomInbox", isDirectory: true)
        let router = LabRouter(inboxURL: inbox)

        router.drainSharedInbox()

        XCTAssertFalse(router.isOpen)
        XCTAssertTrue(router.handedIn.isEmpty)
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: inbox.path, isDirectory: &isDir) && isDir.boolValue,
                      "the slot is created so the extension always has somewhere to drop")
    }

    @MainActor
    func test_photosHandedInFromAnotherAppOpenTheLab() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let photo = dir.appendingPathComponent("IMG_0001.jpg")
        let data = Fixtures.jpegData()
        try data.write(to: photo)
        let router = LabRouter(inboxURL: dir)

        router.receive(url: dir.appendingPathComponent("missing.jpg"))
        XCTAssertFalse(router.isOpen, "nothing readable, nothing handed in")

        router.receive(url: photo)
        XCTAssertEqual(router.handedIn, [data])
        XCTAssertTrue(router.isOpen)
    }

    /// The studio sheet must be gone before the lab cover goes up, or the
    /// second modal is silently dropped — and leaving the lab puts the
    /// studio back.
    @MainActor
    func test_theStudioStepsAsideForTheLabAndComesBack() {
        let router = LabRouter(inboxURL: FileManager.default.temporaryDirectory)
        router.studioOpen = true

        router.open()
        XCTAssertFalse(router.studioOpen, "the studio is asked to leave first")
        XCTAssertFalse(router.isOpen, "the lab waits for the sheet to finish going")

        router.studioDidDismiss()
        XCTAssertTrue(router.isOpen)

        router.close()
        XCTAssertFalse(router.isOpen)
        router.labDidDismiss()
        XCTAssertTrue(router.studioOpen, "back to the studio you came from")
    }

    @MainActor
    func test_theLabFromTheCameraReturnsToTheCamera() {
        let router = LabRouter(inboxURL: FileManager.default.temporaryDirectory)
        router.open()
        XCTAssertTrue(router.isOpen, "no sheet in the way: straight in")
        router.studioDidDismiss()
        router.close()
        router.labDidDismiss()
        XCTAssertFalse(router.studioOpen, "you came from the camera — no studio pops up")
    }
}

/// The household: who arrives when, and that nobody ever leaves.
final class PetHouseholdTests: XCTestCase {

    @MainActor
    private func household() -> (PetHousehold, UserDefaults, Ledger) {
        let (d, suite) = Fixtures.defaults()
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        let ledger = Ledger(loadingFromDisk: false)
        return (PetHousehold(defaults: d, ledger: ledger), d, ledger)
    }

    @MainActor
    func test_arrivalsFollowTheDevelopedRolls() {
        let (h, _, ledger) = household()
        let schedule: [(rolls: Int, dogs: Int, cats: Int)] = [
            (0, 0, 0), (1, 1, 0), (2, 1, 0), (3, 1, 1), (4, 2, 1), (6, 2, 2), (7, 3, 2),
            (13, 5, 4), (100, DogBreed.allCases.count, CatCoat.allCases.count),
        ]
        for step in schedule {
            h.syncWithProgress(developedRolls: step.rolls)
            XCTAssertEqual(h.ownedDogs.count, step.dogs, "dogs after \(step.rolls) rolls")
            XCTAssertEqual(h.ownedCats.count, step.cats, "cats after \(step.rolls) rolls")
            XCTAssertEqual(Set(h.ownedDogs).count, h.ownedDogs.count, "no duplicate dogs")
            XCTAssertEqual(Set(h.ownedCats).count, h.ownedCats.count, "no duplicate cats")
            XCTAssertEqual(ledger.stats[.petsRegistered], step.dogs + step.cats)
        }
    }

    @MainActor
    func test_adoptionsAreForever() {
        let (h, d, _) = household()
        h.syncWithProgress(developedRolls: 10)
        let dogs = h.ownedDogs, cats = h.ownedCats
        h.syncWithProgress(developedRolls: 0)   // e.g. every box deleted
        XCTAssertEqual(h.ownedDogs, dogs)
        XCTAssertEqual(h.ownedCats, cats)

        let relaunched = PetHousehold(defaults: d, ledger: Ledger(loadingFromDisk: false))
        XCTAssertEqual(relaunched.ownedDogs, dogs, "the household is persisted")
        XCTAssertEqual(relaunched.ownedCats, cats)
    }

    @MainActor
    func test_petsCanBeKeptOutOfTheRoom() {
        let (h, d, _) = household()
        h.syncWithProgress(developedRolls: 3)
        XCTAssertTrue(h.dogsEnabled && h.catsEnabled, "everyone is welcome by default")
        XCTAssertNotNil(h.pickDog())
        XCTAssertNotNil(h.pickCat())
        h.dogsEnabled = false
        XCTAssertNil(h.pickDog())
        XCTAssertNotNil(h.pickCat())
        XCTAssertFalse(PetHousehold(defaults: d, ledger: Ledger(loadingFromDisk: false)).dogsEnabled,
                       "the choice is remembered")
    }
}

/// The kitchen calendar's grid.
final class MonthCalendarTests: XCTestCase {

    private func calendar(firstWeekday: Int = 1) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        cal.firstWeekday = firstWeekday
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ cal: Calendar) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func test_aLeapFebruary() {
        let cal = calendar()
        let days = MonthCalendarView.monthDays(for: date(2028, 2, 20, cal), calendar: cal)
        // 1 Feb 2028 is a Tuesday: Sunday and Monday are blank.
        XCTAssertEqual(Array(days.prefix(2)), [nil, nil])
        XCTAssertEqual(days.compactMap { $0 }, Array(1...29))
        XCTAssertEqual(days.count, 31)
    }

    func test_aMonthThatStartsOnSundayHasNoPadding() {
        let cal = calendar()
        let days = MonthCalendarView.monthDays(for: date(2026, 2, 1, cal), calendar: cal)
        XCTAssertEqual(days.first, 1)
        XCTAssertEqual(days.compactMap { $0 }, Array(1...28))
    }

    func test_aMonthThatStartsOnSaturdayHasSixBlanks() {
        let cal = calendar()
        let days = MonthCalendarView.monthDays(for: date(2026, 8, 31, cal), calendar: cal)
        XCTAssertEqual(days.prefix(6).filter { $0 == nil }.count, 6)
        XCTAssertEqual(days[6], 1)
        XCTAssertEqual(days.last, 31)
    }

    /// The header is printed S M T W T F S, so a Monday-first locale must
    /// still lay the grid out Sunday-first.
    func test_theGridMatchesTheSundayFirstHeaderInEveryLocale() {
        let sundayFirst = calendar(firstWeekday: 1)
        let mondayFirst = calendar(firstWeekday: 2)
        let d = date(2028, 2, 10, sundayFirst)
        XCTAssertEqual(MonthCalendarView.monthDays(for: d, calendar: mondayFirst),
                       MonthCalendarView.monthDays(for: d, calendar: sundayFirst))
    }
}
