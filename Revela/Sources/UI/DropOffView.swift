import SwiftUI

/// The mail-off ritual: the roll rewinds, drops into a padded mailer, gets
/// stamped with its ready date, and leaves for the lab. Pure theater — the
/// store already did the bookkeeping — but this is the moment that makes the
/// wait feel real.
struct DropOffView: View {
    @Environment(\.dismiss) private var dismiss
    let roll: Roll

    private enum Phase: Int, Comparable {
        case rewinding, canisterDrops, flapCloses, stamped, sent
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    @State private var phase: Phase = .rewinding
    @State private var crankAngle: Double = 0

    private var readyDate: Date {
        if case .atLab(let ready) = roll.status { return ready }
        return Date()
    }

    var body: some View {
        ZStack {
            Theme.darkroom.ignoresSafeArea()

            VStack(spacing: 30) {
                Spacer()

                if phase == .rewinding {
                    rewinding
                        .transition(.opacity)
                } else {
                    mailer
                        .transition(.opacity)
                }

                Spacer()

                Text(caption)
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.silver)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    .padding(.bottom, 20)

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
                    .transition(.opacity)
                    .padding(.bottom, 40)
                } else {
                    Color.clear.frame(height: 84)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: phase)
        }
        .interactiveDismissDisabled(phase != .sent)
        .onAppear { run() }
    }

    private var caption: String {
        switch phase {
        case .rewinding: return "Rewinding \(roll.shotsUsed) frames…"
        case .canisterDrops: return "Into the mailer."
        case .flapCloses: return "Sealed."
        case .stamped: return "\(roll.service.label)"
        case .sent: return "Off to the lab. Ready \(readyDate.formatted(date: .abbreviated, time: .shortened)).\nWe'll ring you."
        }
    }

    // MARK: - Scene 1: the crank

    private var rewinding: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.8), Color(white: 0.4)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 110, height: 110)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(white: 0.2))
                .frame(width: 60, height: 9)
                .rotationEffect(.degrees(crankAngle))
        }
        .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
    }

    // MARK: - Scene 2: the mailer

    private var mailer: some View {
        ZStack {
            // Padded envelope, addressed like real mail — everything on the
            // face sits BELOW the flap line so nothing hides or misaligns.
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(red: 0.80, green: 0.68, blue: 0.48),
                                              Color(red: 0.68, green: 0.55, blue: 0.36)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 250, height: 170)
                .overlay(alignment: .topLeading) {
                    // Sender, tucked below the flap line
                    VStack(alignment: .leading, spacing: 1) {
                        Text("THE PHOTOGRAPHER")
                        Text("36 EXPOSURE LANE")
                    }
                    .font(Theme.edge(6.5))
                    .foregroundStyle(Color(red: 0.35, green: 0.26, blue: 0.15))
                    .padding(.leading, 12)
                    .padding(.top, 64)
                }
                .overlay(alignment: .topTrailing) {
                    PostageStamp(seed: roll.id.hashValue)
                        .scaleEffect(0.72)
                        .padding(.trailing, 6)
                        .padding(.top, 56)
                }
                .overlay(alignment: .leading) {
                    // Addressed to the lab, in its clear zone
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Revela Lab")
                            .font(.custom("SnellRoundhand-Bold", size: 16))
                        Text("1 Safelight Way")
                            .font(.custom("SnellRoundhand", size: 12))
                        Text("Darkroom County, F/8")
                            .font(.custom("SnellRoundhand", size: 12))
                    }
                    .foregroundStyle(Color(red: 0.25, green: 0.2, blue: 0.32))
                    .padding(.leading, 34)
                    .offset(y: 26)
                }
                .overlay(alignment: .bottomTrailing) {
                    if phase >= .stamped {
                        VStack(spacing: 0) {
                            Text("READY")
                            Text(readyDate.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                        }
                        .font(Theme.edge(7.5))
                        .foregroundStyle(Theme.stopBath)
                        .padding(5)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.stopBath, lineWidth: 1.4))
                        .rotationEffect(.degrees(-7))
                        .padding(.trailing, 8)
                        .padding(.bottom, 6)
                        .transition(.scale(scale: 1.7).combined(with: .opacity))
                    }
                }

            // Flap
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 0.74, green: 0.61, blue: 0.42))
                .frame(width: 250, height: 56)
                .rotation3DEffect(.degrees(phase >= .flapCloses ? 0 : -140),
                                  axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.4)
                .offset(y: -57)
                .animation(.spring(duration: 0.5, bounce: 0.2), value: phase)

            // The canister dropping in
            if phase == .canisterDrops {
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.75), Color(white: 0.3)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 44, height: 64)
                    .transition(.asymmetric(
                        insertion: .offset(y: -260).combined(with: .opacity),
                        removal: .opacity))
            }
        }
        .offset(x: phase == .sent ? 500 : 0)
        .rotationEffect(.degrees(phase == .sent ? 10 : 0))
        .animation(.easeIn(duration: 0.45), value: phase)
    }

    // MARK: - Direction

    private func run() {
        let rewindTime = SoundEngine.rewindDuration(frames: roll.shotsUsed)
        SoundEngine.shared.playRewind(frames: roll.shotsUsed)
        withAnimation(.linear(duration: rewindTime)) {
            crankAngle = 360 * Double(max(2, roll.shotsUsed / 4))
        }

        after(rewindTime + 0.2) {
            phase = .canisterDrops
            SoundEngine.shared.play(.filmLoad, volume: 0.5, after: 0.1)
        }
        after(rewindTime + 1.3) {
            phase = .flapCloses
            SoundEngine.shared.play(.envelope, volume: 0.8)
        }
        after(rewindTime + 2.1) {
            phase = .stamped
            SoundEngine.shared.play(.stamp)
            Haptics.shutter()
        }
        after(rewindTime + 3.0) {
            phase = .sent
            SoundEngine.shared.play(.mailWhoosh)
        }
    }

    private func after(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation { work() }
        }
    }
}
