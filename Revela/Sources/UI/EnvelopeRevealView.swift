import SwiftUI

/// The moment the whole app exists for: your envelope, back from the lab.
/// Slide a finger across the flap to tear it — feel every perforation —
/// then the flap lifts and your prints rise out to meet you.
struct EnvelopeRevealView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll
    let onOpened: () -> Void

    private enum Stage { case sealed, torn, open }
    @State private var stage: Stage = .sealed
    @State private var tearProgress: CGFloat = 0
    @State private var lastTick = 0
    @State private var printsRise = false

    private let envelopeWidth: CGFloat = 320
    private var envelopeHeight: CGFloat { envelopeWidth * 0.68 }

    var body: some View {
        ZStack {
            Theme.darkroom.ignoresSafeArea()
            RadialGradient(colors: [Theme.amber.opacity(0.10), .clear],
                           center: .center, startRadius: 60, endRadius: 460)
                .ignoresSafeArea()

            VStack(spacing: 30) {
                Spacer()

                ZStack {
                    envelope

                    // The prints, rising out once it's open
                    if stage == .open {
                        printsPeek
                            .offset(y: printsRise ? -envelopeHeight * 0.72 : 0)
                            .opacity(printsRise ? 1 : 0)
                    }
                }
                .frame(width: envelopeWidth, height: envelopeHeight + 120)

                Text(caption)
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.silver)
                    .contentTransition(.opacity)

                if stage == .open {
                    Button {
                        onOpened()
                        dismiss()
                    } label: {
                        Text("See the prints")
                            .font(Theme.display(16))
                            .foregroundStyle(Theme.darkroom)
                            .padding(.horizontal, 26)
                            .padding(.vertical, 12)
                            .background(Theme.amber, in: Capsule())
                    }
                    .transition(.opacity)
                }

                Spacer()
            }
            .animation(.spring(duration: 0.5), value: stage)
        }
        .statusBarHidden()
        .onAppear { SoundEngine.shared.play(.envelope, volume: 0.5) }
    }

    private var caption: String {
        switch stage {
        case .sealed: return "Run your finger across the flap."
        case .torn: return "…"
        case .open: return "\(roll.shotsUsed) frames of \(roll.stock.name), back home."
        }
    }

    // MARK: The envelope itself

    private var envelope: some View {
        ZStack(alignment: .top) {
            // Body
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [Color(red: 0.88, green: 0.83, blue: 0.72),
                                              Color(red: 0.80, green: 0.74, blue: 0.62)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: envelopeWidth, height: envelopeHeight)
                .overlay {
                    VStack(spacing: 5) {
                        Text("REVELA LAB")
                            .font(Theme.display(18))
                        Text("\(roll.stock.name) · \(roll.shotsUsed) EXPOSURES")
                            .font(Theme.edge(9))
                    }
                    .foregroundStyle(Color(red: 0.36, green: 0.28, blue: 0.18))
                    .offset(y: 16)
                }
                .overlay(alignment: .topTrailing) {
                    // Postage
                    RoundedRectangle(cornerRadius: 2)
                        .strokeBorder(Theme.stopBath.opacity(0.7),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                        .frame(width: 38, height: 44)
                        .overlay {
                            Image(systemName: "film")
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.stopBath.opacity(0.7))
                        }
                        .rotationEffect(.degrees(3))
                        .padding(10)
                }

            // Flap: tears along the top, then swings open
            flap
        }
        .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
    }

    private var flap: some View {
        ZStack(alignment: .leading) {
            // Flap face
            EnvelopeFlapShape()
                .fill(LinearGradient(colors: [Color(red: 0.84, green: 0.78, blue: 0.66),
                                              Color(red: 0.76, green: 0.70, blue: 0.58)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(EnvelopeFlapShape().stroke(.black.opacity(0.12), lineWidth: 1))

            // The tear line eating across the fold
            if stage == .sealed, tearProgress > 0 {
                TearLine(progress: tearProgress)
                    .stroke(Color(red: 0.55, green: 0.48, blue: 0.38),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .frame(width: envelopeWidth, height: envelopeHeight * 0.46)
        .rotation3DEffect(.degrees(stage == .sealed ? 0 : -168),
                          axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.35)
        .animation(.spring(duration: 0.65, bounce: 0.25), value: stage)
        .contentShape(Rectangle())
        .gesture(tearGesture)
    }

    private var tearGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard stage == .sealed else { return }
                let progress = min(1, max(0, value.translation.width / (envelopeWidth * 0.85)))
                tearProgress = max(tearProgress, abs(progress))
                // Perforation ticks under the finger
                let tick = Int(tearProgress * 12)
                if tick != lastTick {
                    lastTick = tick
                    SoundEngine.shared.play(.rustle, volume: 0.5)
                    Haptics.detent()
                }
            }
            .onEnded { _ in
                guard stage == .sealed else { return }
                if tearProgress > 0.85 {
                    openUp()
                } else {
                    withAnimation(.spring(duration: 0.4)) { tearProgress = 0 }
                    lastTick = 0
                }
            }
    }

    private func openUp() {
        SoundEngine.shared.play(.envelope)
        Haptics.shutter()
        stage = .torn
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.spring(duration: 0.6, bounce: 0.3)) { stage = .open }
            SoundEngine.shared.play(.boxOpen, volume: 0.5, after: 0.25)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.spring(duration: 0.7, bounce: 0.22)) { printsRise = true }
            SoundEngine.shared.play(.photoFlip, volume: 0.7, after: 0.1)
            Haptics.advance()
        }
    }

    // The top few prints, peeking out
    private var printsPeek: some View {
        ZStack {
            ForEach(Array(roll.frames.prefix(3).enumerated()), id: \.element.id) { i, frame in
                PeekPrint(roll: roll, frame: frame)
                    .rotationEffect(.degrees(Double(i) * 4 - 4))
                    .offset(x: CGFloat(i) * 8 - 8, y: CGFloat(i) * -6)
            }
        }
    }
}

private struct PeekPrint: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(white: 0.15)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .frame(width: 190, height: 132)
        .clipped()
        .padding(7)
        .background(Color(red: 0.96, green: 0.95, blue: 0.91))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 5)
        .task {
            guard image == nil else { return }
            let url = store.developedURL(roll, frame: frame)
            let isVideo = frame.isVideo
            image = await Task.detached {
                isVideo ? ImageLoading.videoPoster(url: url, maxDimension: 400)
                        : ImageLoading.downsampled(url: url, maxDimension: 400)
            }.value
        }
    }
}

private struct EnvelopeFlapShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: rect.width, y: 0))
        p.addLine(to: CGPoint(x: rect.width / 2, y: rect.height))
        p.closeSubpath()
        return p
    }
}

/// A jagged tear working its way across the fold.
private struct TearLine: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let endX = rect.width * progress
        p.move(to: CGPoint(x: 0, y: 3))
        var x: CGFloat = 0
        var up = true
        while x < endX {
            x += 9
            p.addLine(to: CGPoint(x: min(x, endX), y: up ? 6.5 : 1.5))
            up.toggle()
        }
        return p
    }
}
