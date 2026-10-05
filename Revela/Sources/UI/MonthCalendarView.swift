import SwiftUI

/// The wall calendar, opened up: this month at full size, with reveal days
/// circled in pen — and crossed out once they've come and gone.
struct MonthCalendarView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss

    private let cal = Calendar.current
    private let paper = Color(red: 0.94, green: 0.92, blue: 0.86)
    private let ink = Color(red: 0.28, green: 0.24, blue: 0.20)

    /// Days this month a roll is due back (today or later).
    private var expectedDays: Set<Int> {
        var days: Set<Int> = []
        for roll in store.rolls {
            if case .atLab(let ready) = roll.status,
               cal.isDate(ready, equalTo: Date(), toGranularity: .month) {
                days.insert(cal.component(.day, from: ready))
            }
        }
        return days
    }

    /// Days this month a roll actually came back.
    private var receivedDays: Set<Int> {
        var days: Set<Int> = []
        for roll in store.rolls {
            if let received = roll.receivedAt,
               cal.isDate(received, equalTo: Date(), toGranularity: .month) {
                days.insert(cal.component(.day, from: received))
            }
        }
        return days
    }

    var body: some View {
        VStack(spacing: 0) {
            // Red header, like the little one on the wall
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(8)
                }
                .accessibilityLabel("Close")
                .accessibilityIdentifier("calendar.close")
                Spacer()
                Text(Date().formatted(.dateTime.month(.wide).year()).uppercased())
                    .font(Theme.display(19))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("calendar.title")
                Spacer()
                Color.clear.frame(width: 36, height: 36)
            }
            .padding(.vertical, 10)
            .background(Theme.stopBath)

            // Weekday header
            HStack(spacing: 0) {
                ForEach(["S", "M", "T", "W", "T", "F", "S"], id: \.self) { day in
                    Text(day)
                        .font(Theme.edge(11))
                        .foregroundStyle(ink.opacity(0.5))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 10)

            // The grid
            let today = cal.component(.day, from: Date())
            let days = monthDays()
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    ZStack {
                        if let day {
                            Text("\(day)")
                                .font(.custom("Noteworthy-Bold", size: 17))
                                .foregroundStyle(day == today ? Theme.stopBath : ink)

                            if expectedDays.contains(day) && day >= today {
                                // Circled in pen: a roll comes home this day
                                HandCircle(seed: day)
                                    .stroke(Theme.stopBath,
                                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                                    .frame(width: 40, height: 34)
                            }
                            if receivedDays.contains(day) {
                                // Crossed off: that envelope's been collected
                                HandX(seed: day)
                                    .stroke(ink.opacity(0.75),
                                            style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                                    .frame(width: 24, height: 24)
                            }
                        }
                    }
                    .frame(height: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.map(String.init) ?? "")
                    .accessibilityValue(day.map(marks) ?? "")
                    .accessibilityIdentifier(day.map { "calendar.day.\($0)" } ?? "calendar.blank")
                }
            }
            .padding(.horizontal, 14)

            Spacer(minLength: 12)

            // Legend, penciled at the bottom
            HStack(spacing: 22) {
                HStack(spacing: 7) {
                    HandCircle(seed: 3)
                        .stroke(Theme.stopBath, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 26, height: 20)
                    Text("a roll comes home")
                }
                HStack(spacing: 7) {
                    HandX(seed: 5)
                        .stroke(ink.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 16, height: 16)
                    Text("picked up")
                }
            }
            .font(.custom("Noteworthy-Bold", size: 13))
            .foregroundStyle(ink.opacity(0.7))
            .padding(.bottom, 26)
        }
        .background(
            ZStack {
                paper
                Speckle(density: 400, lightAlpha: 0.12, darkAlpha: 0.04, seed: 0xCA1)
            }
            .ignoresSafeArea()
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.root")
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.light)
    }

    /// Leading nils pad the first weekday; then the days of this month.
    /// "expected", "received", both, or nothing — what's drawn on a day.
    private func marks(_ day: Int) -> String {
        let today = cal.component(.day, from: Date())
        var marks: [String] = []
        if expectedDays.contains(day) && day >= today { marks.append("expected") }
        if receivedDays.contains(day) { marks.append("received") }
        return marks.joined(separator: " ")
    }

    private func monthDays() -> [Int?] {
        Self.monthDays(for: Date(), calendar: cal)
    }

    /// The grid for `date`'s month: Sunday-first, matching the S M T W T F S
    /// header whatever the locale's first weekday is.
    static func monthDays(for date: Date, calendar cal: Calendar) -> [Int?] {
        guard let interval = cal.dateInterval(of: .month, for: date),
              let dayCount = cal.range(of: .day, in: .month, for: date)?.count else { return [] }
        let firstWeekday = cal.component(.weekday, from: interval.start)
        return Array(repeating: nil, count: firstWeekday - 1)
            + (1...dayCount).map { Optional($0) }
    }
}

/// A pen circle that never quite closes — drawn by a human hand.
struct HandCircle: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX, cy = rect.midY
        let rx = rect.width / 2 - 2, ry = rect.height / 2 - 2
        var rng = UInt64(truncatingIfNeeded: seed &* 2654435761)
        func jitter() -> CGFloat {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((rng >> 33) % 100) / 100 * 3 - 1.5
        }
        let steps = 26
        for i in 0...steps {
            // A bit over a full turn, ending offset from the start
            let angle = Double(i) / Double(steps) * 2.15 * .pi - 0.4
            let point = CGPoint(x: cx + cos(angle) * (rx + jitter()),
                                y: cy + sin(angle) * (ry + jitter()))
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        return p
    }
}

/// Two quick strokes of the pen.
struct HandX: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        var p = Path()
        var rng = UInt64(truncatingIfNeeded: seed &* 998244353)
        func jitter() -> CGFloat {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((rng >> 33) % 100) / 100 * 4 - 2
        }
        p.move(to: CGPoint(x: rect.minX + jitter(), y: rect.minY + jitter()))
        p.addQuadCurve(to: CGPoint(x: rect.maxX + jitter(), y: rect.maxY + jitter()),
                       control: CGPoint(x: rect.midX + jitter() * 2, y: rect.midY))
        p.move(to: CGPoint(x: rect.maxX + jitter(), y: rect.minY + jitter()))
        p.addQuadCurve(to: CGPoint(x: rect.minX + jitter(), y: rect.maxY + jitter()),
                       control: CGPoint(x: rect.midX, y: rect.midY + jitter() * 2))
        return p
    }
}
