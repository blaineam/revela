import SwiftUI

/// The darkroom ledger: a ruled logbook page kept on the same stationery as
/// the owner's manual, because it came out of the same drawer.
///
/// Entries that have happened are stamped in stop-bath red and dated. Entries
/// that haven't are pencil — faint, with their standing where a standing means
/// something. Nothing is hidden and nothing is teased; a ledger you can't read
/// ahead in isn't a ledger.
struct LedgerView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var ledger = Ledger.shared

    private let paper = Color(red: 0.93, green: 0.90, blue: 0.82)
    private let ink = Color(red: 0.24, green: 0.20, blue: 0.16)
    private let rule = Color(red: 0.42, green: 0.48, blue: 0.55)

    /// The numbers worth printing at the top of the page.
    private let headline: [Tally] = [
        .rollsDeveloped, .framesDeveloped, .honestRollsDeveloped,
        .handDevelopedRolls, .projectorRunsCompleted, .longestCarryDays,
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cover
                tallies
                Rectangle().frame(height: 1).foregroundStyle(ink.opacity(0.35))
                ForEach(Array(Achievement.catalog.enumerated()), id: \.element.id) { i, entry in
                    row(number: i + 1, entry)
                }
                colophon
            }
            .padding(24)
            .foregroundStyle(ink)
        }
        #if DEBUG
        // Sixteen entries don't fit a phone, and the simulator can't be
        // scrolled from a script — `-ledgerBottom` opens on the last page so
        // the tail of the ledger can be captured and checked.
        .defaultScrollAnchor(
            ProcessInfo.processInfo.arguments.contains("-ledgerBottom") ? .bottom : .top)
        #endif
        .background(
            ZStack {
                paper
                Speckle(density: 420, lightAlpha: 0.14, darkAlpha: 0.04, seed: 0x1ED6)
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.6))
                    .padding(10)
                    .background(ink.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Close the ledger")
            .accessibilityIdentifier("ledger.close")
            .padding(14)
            .clearOfStatusColumn()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ledger.root")
        .preferredColorScheme(.light)
    }

    // MARK: - Cover block

    private var cover: some View {
        VStack(spacing: 6) {
            Text("THE DARKROOM LEDGER")
                .font(Theme.display(21))
                .multilineTextAlignment(.center)
            Text("KEPT BY HAND · KEPT HERE")
                .font(Theme.edge(9))
                .kerning(2.4)
                .foregroundStyle(ink.opacity(0.55))
            Text("\(ledger.earnedCount) of \(Achievement.catalog.count) entries filed")
                .accessibilityIdentifier("ledger.count")
                .font(Theme.edge(11))
                .padding(.top, 4)
            if let opened = ledger.stats.opened {
                Text("Opened \(opened.formatted(date: .abbreviated, time: .omitted))")
                    .font(Theme.edge(8))
                    .foregroundStyle(ink.opacity(0.45))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .overlay(Rectangle().frame(height: 2).foregroundStyle(ink), alignment: .bottom)
    }

    // MARK: - The running totals

    private var tallies: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RUNNING TOTALS")
                .font(Theme.edge(10))
                .kerning(1.6)
                .foregroundStyle(ink.opacity(0.6))
            VStack(spacing: 0) {
                ForEach(headline, id: \.self) { tally in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(tally.caption)
                            .font(.system(size: 13))
                        Text(String(repeating: "·", count: 60))
                            .font(.system(size: 11))
                            .foregroundStyle(ink.opacity(0.3))
                            .lineLimit(1)
                            .layoutPriority(-1)
                        Text("\(ledger.stats[tally])")
                            .font(Theme.display(15))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 3)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("stocks shot and developed")
                        .font(.system(size: 13))
                    Text(String(repeating: "·", count: 60))
                        .font(.system(size: 11))
                        .foregroundStyle(ink.opacity(0.3))
                        .lineLimit(1)
                        .layoutPriority(-1)
                    Text("\(ledger.stats.stocksDeveloped.count) / \(FilmStock.catalog.count)")
                        .font(Theme.display(15))
                        .monospacedDigit()
                }
                .padding(.vertical, 3)
            }
        }
    }

    // MARK: - One entry

    private func row(number: Int, _ entry: Achievement) -> some View {
        let earned = ledger.isEarned(entry)
        return HStack(alignment: .top, spacing: 12) {
            Text(String(format: "%02d", number))
                .font(Theme.edge(11))
                .foregroundStyle(ink.opacity(earned ? 0.55 : 0.3))
                .padding(.top, 3)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(Theme.display(16))
                    .foregroundStyle(ink.opacity(earned ? 1 : 0.42))
                Text(earned ? entry.line : entry.hint)
                    .font(.system(size: 12.5))
                    .italic(!earned)
                    .lineSpacing(2)
                    .foregroundStyle(ink.opacity(earned ? 0.75 : 0.4))
                if !earned, let standing = entry.standing(in: ledger.stats) {
                    ProgressRule(fraction: entry.progress(in: ledger.stats),
                                 label: standing, ink: ink, rule: rule)
                        .padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if earned {
                LedgerStamp(date: ledger.earnedOn(entry) ?? Date())
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            Rectangle()
                .frame(height: 0.6)
                .foregroundStyle(rule.opacity(0.35))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(earned ? "stamped" : "pencil")
        .accessibilityIdentifier("ledger.entry.\(entry.id)")
    }

    private var colophon: some View {
        VStack(spacing: 5) {
            Text("This ledger stays in this room.")
                .font(Theme.edge(9))
            Text("No account, no server, no scoreboard. Nothing on this page has\never been sent anywhere, and there is no code in Revela that could.")
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .foregroundStyle(ink.opacity(0.5))
            Text("No. 002 · Printed where the light is safe")
                .font(Theme.edge(8))
                .foregroundStyle(ink.opacity(0.4))
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
    }
}

// MARK: - Furniture

/// The rubber stamp the lab hits a finished job with.
private struct LedgerStamp: View {
    let date: Date

    var body: some View {
        VStack(spacing: 1) {
            Text("FILED")
                .font(Theme.edge(10))
                .kerning(2)
            Text(date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits)))
                .font(Theme.edge(7.5))
        }
        .foregroundStyle(Theme.stopBath.opacity(0.82))
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .overlay(
            RoundedRectangle(cornerRadius: 2)
                .stroke(Theme.stopBath.opacity(0.72), lineWidth: 1.6)
        )
        .rotationEffect(.degrees(-7))
        .opacity(0.9)
    }
}

/// How far along an unfiled entry is — a pencil rule, not a progress bar.
private struct ProgressRule: View {
    let fraction: Double
    let label: String
    let ink: Color
    let rule: Color

    var body: some View {
        HStack(spacing: 7) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .frame(height: 2)
                        .foregroundStyle(rule.opacity(0.3))
                    Rectangle()
                        .frame(width: max(0, min(1, fraction)) * geo.size.width, height: 2)
                        .foregroundStyle(ink.opacity(0.55))
                }
                .frame(height: geo.size.height, alignment: .center)
            }
            .frame(height: 6)
            Text(label)
                .font(Theme.edge(9))
                .monospacedDigit()
                .foregroundStyle(ink.opacity(0.5))
        }
    }
}

/// The card that slides in when something gets filed — Revela's own voice,
/// not a system banner. Dismissed by tapping, or it retires on its own.
struct LedgerStampCard: View {
    @ObservedObject private var ledger = Ledger.shared

    var body: some View {
        VStack {
            if let entry = ledger.freshStamp {
                card(entry)
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        Haptics.detent()
                        DispatchQueue.main.asyncAfter(deadline: .now() + Self.dwell) {
                            if ledger.freshStamp?.id == entry.id { retire() }
                        }
                    }
            }
            Spacer(minLength: 0)
        }
        .animation(.spring(duration: 0.55), value: ledger.freshStamp?.id)
        .allowsHitTesting(ledger.freshStamp != nil)
    }

    /// How long a card stays before retiring on its own. The UI tests get
    /// longer to find (and tap) it on a busy simulator.
    private static var dwell: TimeInterval {
        #if DEBUG
        if UITestMode.isOn { return 15 }
        #endif
        return 4.5
    }

    private func retire() {
        withAnimation(.spring(duration: 0.5)) { ledger.freshStamp = nil }
    }

    private func card(_ entry: Achievement) -> some View {
        HStack(alignment: .top, spacing: 11) {
            VStack(spacing: 1) {
                Text("FILED")
                    .font(Theme.edge(9))
                    .kerning(1.6)
            }
            .foregroundStyle(Theme.stopBath.opacity(0.85))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 2)
                .stroke(Theme.stopBath.opacity(0.7), lineWidth: 1.4))
            .rotationEffect(.degrees(-8))

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(Theme.display(15))
                Text(entry.line)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
        .padding(13)
        .background(
            ZStack {
                Color(red: 0.93, green: 0.90, blue: 0.82)
                Speckle(density: 160, lightAlpha: 0.12, darkAlpha: 0.03, seed: 0xCA5D)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4)
            .stroke(Theme.ink.opacity(0.25), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .rotationEffect(.degrees(-0.7))
        .onTapGesture { retire() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("ledgerStamp.card")
    }
}
