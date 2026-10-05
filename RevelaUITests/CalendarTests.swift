import XCTest

/// The month calendar on the fridge wall.
final class CalendarTests: RevelaUITestCase {
    func test_calendarPad_opens_currentMonthTitle_revealDayCircled_close() {
        launchStudio()
        let pad = el("fridge.calendarPad")
        waitForHittable(pad)
        pad.tap()
        waitFor(el("calendar.root"))

        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.setLocalizedDateFormatFromTemplate("MMMMy")
        let now = Date()
        waitForLabel(el("calendar.title"), f.string(from: now).uppercased())

        let cal = Calendar.current
        // The demo's velvet roll comes home in 40 minutes.
        let ready = now.addingTimeInterval(2400)
        if cal.isDate(ready, equalTo: now, toGranularity: .month) {
            let day = el("calendar.day.\(cal.component(.day, from: ready))")
            XCTAssertTrue((day.value as? String ?? "").contains("expected"))
        }
        // The demo box was picked up two days ago, the envelope an hour ago.
        let pickedUp = now.addingTimeInterval(-3600)
        if cal.isDate(pickedUp, equalTo: now, toGranularity: .month) {
            let day = el("calendar.day.\(cal.component(.day, from: pickedUp))")
            XCTAssertTrue((day.value as? String ?? "").contains("received"))
        }
        // An ordinary day carries no marks.
        let plain = (1...28).first { d in
            abs(d - cal.component(.day, from: now)) > 3
        }!
        XCTAssertEqual(el("calendar.day.\(plain)").value as? String ?? "", "")

        button("calendar.close").tap()
        waitForGone(el("calendar.root"))
    }
}
