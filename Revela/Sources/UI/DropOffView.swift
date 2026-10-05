import SwiftUI

/// The mail-off ritual, on the same desk the film was loaded on: the roll
/// rewinds, the camera back opens, the canister comes OUT, drops into the
/// padded mailer through its open flap, gets sealed, stamped, and leaves.
/// Pure theater — the store already did the bookkeeping — but this is the
/// moment that makes the wait feel real.
struct DropOffView: View {
    @Environment(\.dismiss) private var dismiss
    let roll: Roll

    private enum Phase: Int, Comparable {
        case rewinding, backOpens, takeOut, overMailer, dropIn, flapCloses, stamped, sent
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    @State private var phase: Phase = .rewinding
    @State private var isTea = Bool.random()

    private var readyDate: Date {
        if case .atLab(let ready) = roll.status { return ready }
        return Date()
    }

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let stageScale = min(geo.size.width / 390, geo.size.height / 700, 1.4)

            ZStack {
                DeskSurface()

                deskClutter(size: geo.size, landscape: landscape)

                stage
                    .scaleEffect(stageScale)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.44)

                VStack {
                    Spacer()
                    Text(caption)
                        .font(Theme.edge(13))
                        .foregroundStyle(Color(red: 0.92, green: 0.88, blue: 0.78))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.35), in: Capsule())
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("dropoff.caption")
                        .padding(.bottom, phase == .sent ? 12 : 30)

                    if phase == .sent {
                        Button {
                            dismiss()
                        } label: {
                            Text("Until reveal day")
                                .font(Theme.display(16))
                                .foregroundStyle(Theme.darkroom)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 12)
                                .background(Theme.amber, in: Capsule())
                        }
                        .accessibilityIdentifier("dropoff.done")
                        .transition(.opacity)
                        .padding(.bottom, 34)
                    }
                }
                .animation(.easeInOut(duration: 0.4), value: phase)
            }
        }
        .ignoresSafeArea()
        .interactiveDismissDisabled(phase != .sent)
        .onAppear { run() }
    }

    private var caption: String {
        switch phase {
        case .rewinding: return "Rewinding \(roll.shotsUsed) frames…"
        case .backOpens: return "Open the back."
        case .takeOut: return "There's the roll."
        case .overMailer: return "Into the mailer with it."
        case .dropIn: return "Right down inside."
        case .flapCloses: return "Sealed."
        case .stamped: return "\(roll.service.label)"
        case .sent: return "Off to the lab. Ready \(readyDate.formatted(date: .abbreviated, time: .shortened)).\nWe'll ring you."
        }
    }

    // MARK: The desk around you (same room as loading day)

    @ViewBuilder
    private func deskClutter(size: CGSize, landscape: Bool) -> some View {
        let w = size.width, h = size.height
        if landscape {
            CupTopDown(isTea: isTea).position(x: w * 0.9, y: h * 0.16)
            NotebookTopDown().rotationEffect(.degrees(-7))
                .position(x: w * 0.1, y: h * 0.8)
            LensTopDown(diameter: 50).position(x: w * 0.08, y: h * 0.24)
        } else {
            CupTopDown(isTea: isTea).position(x: w * 0.86, y: h * 0.12)
            NotebookTopDown().rotationEffect(.degrees(7))
                .position(x: w * 0.16, y: h * 0.9)
            LensTopDown(diameter: 46).position(x: w * 0.1, y: h * 0.18)
        }
    }

    // MARK: Center stage: camera above, mailer below

    private var stage: some View {
        VStack(spacing: 104) {
            // The camera, giving up its roll
            ZStack {
                CameraBackTopDown(stock: roll.stock,
                                  doorOpen: phase >= .backOpens && phase < .flapCloses,
                                  canisterIn: phase < .takeOut,
                                  threaded: false)
                    .modifier(RewindShake(active: phase == .rewinding))

                // The canister in transit: out of the chamber, across the
                // desk, and down into the mailer's mouth.
                if phase >= .takeOut, phase <= .dropIn {
                    CanisterTopDown(stock: roll.stock)
                        .scaleEffect(phase == .takeOut ? 0.8 : 0.9)
                        .rotationEffect(.degrees(phase >= .overMailer ? 8 : -4))
                        .offset(x: phase == .takeOut ? -66 : 10,
                                y: phase == .takeOut ? -6
                                   : phase == .overMailer ? 176 : 234)
                        .zIndex(phase == .dropIn ? -1 : 2)   // sinks BEHIND the mailer front
                        .opacity(phase == .dropIn ? 0.0 : 1)
                        .animation(.spring(duration: 0.55, bounce: 0.15), value: phase)
                }
            }
            .zIndex(2)

            // The padded mailer, mouth open and waiting
            MailerTopDown(stock: roll.stock,
                          flapOpen: phase < .flapCloses,
                          stamped: phase >= .stamped,
                          ready: readyDate,
                          service: roll.service)
                .offset(x: phase == .sent ? 560 : 0)
                .rotationEffect(.degrees(phase == .sent ? 9 : 0))
                .animation(.easeIn(duration: 0.5), value: phase == .sent)
                .zIndex(1)
        }
        .animation(.spring(duration: 0.55, bounce: 0.18), value: phase)
    }

    // MARK: Direction

    private func run() {
        let rewindTime = SoundEngine.rewindDuration(frames: roll.shotsUsed)
        SoundEngine.shared.playRewind(frames: roll.shotsUsed)

        after(rewindTime + 0.25) {
            phase = .backOpens
            SoundEngine.shared.play(.windTick, volume: 0.8)
        }
        after(rewindTime + 1.1) {
            phase = .takeOut
            SoundEngine.shared.play(.filmLoad, volume: 0.5)
            Haptics.detent()
        }
        after(rewindTime + 1.9) { phase = .overMailer }
        after(rewindTime + 2.5) {
            phase = .dropIn
            SoundEngine.shared.play(.boxOpen, volume: 0.4)
            Haptics.soft()
        }
        after(rewindTime + 3.2) {
            phase = .flapCloses
            SoundEngine.shared.play(.envelope, volume: 0.8)
        }
        after(rewindTime + 4.0) {
            phase = .stamped
            SoundEngine.shared.play(.stamp)
            Haptics.shutter()
        }
        after(rewindTime + 4.9) {
            phase = .sent
            SoundEngine.shared.play(.mailWhoosh)
        }
    }

    private func after(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(delay)) {
            withAnimation { work() }
        }
    }
}

/// A tiny tremble while the crank runs.
private struct RewindShake: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                content
                    .rotationEffect(.degrees(sin(t * 34) * 0.6))
                    .offset(x: CGFloat(sin(t * 41)) * 0.8)
            }
        } else {
            content
        }
    }
}

/// The padded mailer from above: a pocket whose FRONT panel is in front of
/// the dropping canister, so the roll goes INSIDE, not through.
private struct MailerTopDown: View {
    let stock: FilmStock
    let flapOpen: Bool
    let stamped: Bool
    let ready: Date
    let service: LabService

    var body: some View {
        ZStack(alignment: .top) {
            // Back panel (the canister lands in front of this…)
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(red: 0.62, green: 0.50, blue: 0.33))
                .frame(width: 210, height: 150)

            // Front panel (…and BEHIND this): address, stamp, postmark —
            // everything stays inside the paper, clipped like it's printed.
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(red: 0.80, green: 0.68, blue: 0.48),
                                                  Color(red: 0.68, green: 0.55, blue: 0.36)],
                                         startPoint: .top, endPoint: .bottom))

                VStack(alignment: .leading, spacing: 1) {
                    Text("REVELA LAB")
                        .font(.custom("SnellRoundhand-Bold", size: 15))
                    Text("1 Safelight Way")
                        .font(.custom("SnellRoundhand", size: 11))
                    Text("Darkroom County, F/8")
                        .font(.custom("SnellRoundhand", size: 11))
                }
                .foregroundStyle(Color(red: 0.25, green: 0.2, blue: 0.32))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 26)
                .offset(y: 14)

                if stamped {
                    PostageStamp(seed: stock.id.hashValue)
                        .scaleEffect(0.8)
                        .position(x: 178, y: 34)
                        .transition(.scale(scale: 1.6).combined(with: .opacity))

                    VStack(spacing: 0) {
                        Text("READY")
                        Text(ready.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    }
                    .font(Theme.edge(7.5))
                    .foregroundStyle(Theme.stopBath)
                    .padding(5)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.stopBath, lineWidth: 1.4))
                    .rotationEffect(.degrees(-7))
                    .position(x: 168, y: 122)
                    .transition(.scale(scale: 1.7).combined(with: .opacity))
                }
            }
            .frame(width: 210, height: 128)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .offset(y: 22)

            // The mouth flap: folded back while open, sealing shut after
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 0.74, green: 0.61, blue: 0.42))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(.black.opacity(0.15)).frame(height: 2)
                }
                .frame(width: 210, height: 34)
                .rotation3DEffect(.degrees(flapOpen ? -150 : 0),
                                  axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.4)
                .animation(.spring(duration: 0.5, bounce: 0.2), value: flapOpen)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.4), radius: 8, y: 5)
    }
}
