import SwiftUI

/// The envelope, done properly: it arrives address-side up — stamped,
/// postmarked, addressed to you. Flip it over, break the seal with a pull,
/// the flap swings, and the prints slide up out of it into your hand.
struct EnvelopeRevealView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll
    let onOpened: () -> Void

    private enum Stage { case front, back, open }
    @State private var stage: Stage = .front
    @State private var flipDegrees: Double = 0
    @State private var sealPull: CGFloat = 0
    @State private var printsOut = false
    /// A sealed flap lies ON TOP of the folded back; it only slips beneath
    /// the emerging prints once the opening swing has finished.
    @State private var flapTucked = false

    private let w: CGFloat = 330
    private var h: CGFloat { w * 0.66 }

    var body: some View {
        ZStack {
            Theme.darkroom.ignoresSafeArea()
            RadialGradient(colors: [Theme.amber.opacity(0.10), .clear],
                           center: .center, startRadius: 60, endRadius: 460)
                .ignoresSafeArea()

            VStack(spacing: 26) {
                Spacer()

                envelope
                    .rotation3DEffect(.degrees(flipDegrees), axis: (x: 0, y: 1, z: 0),
                                      perspective: 0.3)
                    .frame(width: w, height: h + 130)

                Text(caption)
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.silver)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("envelope.caption")

                Spacer()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("envelope.root")
        .statusBarHidden()
        .onAppear {
            SoundEngine.shared.play(.envelope, volume: 0.5)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-autoPlay") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { flipOver() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { breakSeal() }
            }
            #endif
        }
    }

    private var caption: String {
        switch stage {
        case .front: return "It's addressed to you. Flip it over."
        case .back: return "Pull the seal."
        case .open: return printsOut ? "Take them." : "…"
        }
    }

    // MARK: The envelope, both faces

    @ViewBuilder
    private var envelope: some View {
        if stage == .front {
            frontFace
                .onTapGesture { flipOver() }
                .gesture(DragGesture(minimumDistance: 25).onEnded { _ in flipOver() })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Envelope, addressed to you")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("envelope.face")
        } else {
            backFace
                // Un-mirror the back so its text reads correctly post-flip
                .scaleEffect(x: -1)
        }
    }

    private var paper: some ShapeStyle {
        LinearGradient(colors: [Color(red: 0.88, green: 0.83, blue: 0.72),
                                Color(red: 0.80, green: 0.74, blue: 0.62)],
                       startPoint: .top, endPoint: .bottom)
    }

    private var frontFace: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(paper)
            .frame(width: w, height: h)
            .overlay(alignment: .topLeading) {
                // The lab's return address — see you there someday
                VStack(alignment: .leading, spacing: 1) {
                    Text("REVELA LAB")
                    Text("1 SAFELIGHT WAY")
                    Text("DARKROOM COUNTY, F/8")
                }
                .font(Theme.edge(7.5))
                .foregroundStyle(Color(red: 0.42, green: 0.33, blue: 0.22))
                .padding(12)
            }
            .overlay(alignment: .topTrailing) {
                PostageStamp(seed: roll.id.hashValue)
                    .padding(10)
            }
            .overlay {
                // Addressed with a fountain pen, to whom it concerns
                VStack(alignment: .leading, spacing: 2) {
                    Text("The Photographer")
                        .font(.custom("SnellRoundhand-Bold", size: 19))
                    Text("36 Exposure Lane")
                        .font(.custom("SnellRoundhand", size: 15))
                    Text("Grainfield, EK 1935")
                        .font(.custom("SnellRoundhand", size: 15))
                }
                .foregroundStyle(Color(red: 0.22, green: 0.20, blue: 0.34))
                .offset(x: 16, y: 14)
            }
            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
    }

    private var backFace: some View {
        ZStack(alignment: .top) {
            // The pocket interior, glimpsed through the V
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(red: 0.62, green: 0.55, blue: 0.44))
                .frame(width: w, height: h)

            // Sealed, the top flap lies ON TOP of the folded back (z 5);
            // once fully open it tucks beneath the emerging prints (z 0.5).
            flap
                .zIndex(flapTucked ? 0.5 : 5)

            // The prints come up out of the pocket: below the V they're
            // hidden behind the folded flaps, above it they're in the light.
            if stage == .open {
                printsPeek
                    // The whole back face is mirrored; un-mirror the prints
                    .scaleEffect(x: -1)
                    .offset(y: printsOut ? -h * 0.62 : h * 0.24)
                    .onTapGesture { takeThem() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("The prints")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("envelope.prints")
                    .zIndex(1)
            }

            // The three folded flaps of a real envelope back:
            // left, right, then bottom over them.
            Group {
                SideFlap(leading: true)
                    .fill(paper)
                    .overlay(SideFlap(leading: true).stroke(.black.opacity(0.14), lineWidth: 1))
                SideFlap(leading: false)
                    .fill(paper)
                    .overlay(SideFlap(leading: false).stroke(.black.opacity(0.14), lineWidth: 1))
                BottomFlap()
                    .fill(paper)
                    .overlay(BottomFlap().stroke(.black.opacity(0.14), lineWidth: 1))
            }
            .frame(width: w, height: h)
            .allowsHitTesting(false)
            .zIndex(2)
        }
        .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
    }

    private var flap: some View {
        EnvelopeFlapShape()
            .fill(LinearGradient(colors: [Color(red: 0.84, green: 0.78, blue: 0.66),
                                          Color(red: 0.76, green: 0.70, blue: 0.58)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(EnvelopeFlapShape().stroke(.black.opacity(0.12), lineWidth: 1))
            .overlay(alignment: .bottom) {
                // The seal: a pressed paper disc with the lab's mark
                ZStack {
                    Circle()
                        .fill(Color(red: 0.72, green: 0.32, blue: 0.24))
                    Text("R")
                        .font(Theme.display(15))
                        .foregroundStyle(Color(red: 0.92, green: 0.82, blue: 0.7))
                }
                .frame(width: 34, height: 34)
                .scaleEffect(1 + sealPull * 0.15)
                .rotationEffect(.degrees(Double(sealPull) * 14))
                .offset(y: 16)
            }
            .frame(width: w, height: h * 0.46)
            .rotation3DEffect(.degrees(stage == .open ? -165 : Double(-sealPull) * 38),
                              axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.35)
            .animation(.spring(duration: 0.6, bounce: 0.25), value: stage)
            .contentShape(Rectangle())
            .gesture(sealGesture)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The seal")
            .accessibilityIdentifier("envelope.seal")
    }

    private var sealGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard stage == .back else { return }
                if sealPull == 0 { Haptics.beginSlide() }
                // Pull up on the flap — the paper fights back harder
                sealPull = min(1, max(0, -value.translation.height / 130))
                Haptics.updateSlide(intensity: 0.1 + Float(sealPull) * 0.7,
                                    sharpness: 0.5)
            }
            .onEnded { _ in
                Haptics.endSlide()
                guard stage == .back else { return }
                if sealPull > 0.75 {
                    breakSeal()
                } else {
                    withAnimation(.spring(duration: 0.4)) { sealPull = 0 }
                }
            }
    }

    // MARK: Choreography

    private func flipOver() {
        SoundEngine.shared.play(.photoFlip, volume: 0.5)
        Haptics.detent()
        withAnimation(.spring(duration: 0.55, bounce: 0.18)) {
            flipDegrees = 180
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.26)) {
            stage = .back
        }
    }

    private func breakSeal() {
        SoundEngine.shared.play(.boxOpen, volume: 0.7)
        Haptics.shutter()
        withAnimation(.spring(duration: 0.6, bounce: 0.3)) { stage = .open }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.35)) {
            flapTucked = true   // swing finished — now the prints ride over it
            withAnimation(.spring(duration: 0.75, bounce: 0.22)) { printsOut = true }
            SoundEngine.shared.play(.photoFlip, volume: 0.7, after: 0.1)
            Haptics.advance()
        }
    }

    private func takeThem() {
        SoundEngine.shared.play(.photoFlip, volume: 0.5)
        Haptics.advance()
        onOpened()
        dismiss()
    }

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

/// A little commemorative stamp — the design is the roll's own luck.
struct PostageStamp: View {
    let seed: Int

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: ["film", "sun.max.fill", "mountain.2.fill",
                               "pawprint.fill", "camera.fill", "moon.stars.fill"][abs(seed) % 6])
                .font(.system(size: 14))
            Text("1¢")
                .font(.system(size: 7, weight: .bold))
        }
        .foregroundStyle(Color(red: 0.35, green: 0.42, blue: 0.6))
        .frame(width: 38, height: 46)
        .background(Color(red: 0.92, green: 0.90, blue: 0.84))
        .overlay {
            Rectangle()
                .strokeBorder(Color(red: 0.35, green: 0.42, blue: 0.6),
                              style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2.5]))
        }
        .rotationEffect(.degrees(2.5))
        .overlay {
            // Postmark
            Circle()
                .stroke(Color(red: 0.3, green: 0.3, blue: 0.34).opacity(0.55), lineWidth: 1.4)
                .frame(width: 40, height: 40)
                .offset(x: -14, y: 8)
        }
    }
}

private struct PeekPrint: View {
    @Environment(\.displayScale) private var displayScale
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
        .task(id: store.frameTick[frame.id] ?? 0) {
            let url = store.developedURL(roll, frame: frame)
            let isVideo = frame.isVideo
            let scale = displayScale
            image = await Task.detached {
                isVideo ? await ImageLoading.videoPoster(url: url, maxDimension: 400)
                        : ImageLoading.downsampled(url: url, maxDimension: 400, displayScale: scale)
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


/// The side folds of the envelope back, meeting near the middle.
private struct SideFlap: Shape {
    let leading: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if leading {
            p.move(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.56, y: rect.height * 0.52))
            p.addLine(to: CGPoint(x: 0, y: rect.height))
        } else {
            p.move(to: CGPoint(x: rect.width, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.52))
            p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        }
        p.closeSubpath()
        return p
    }
}

/// The bottom fold, over the side flaps.
private struct BottomFlap: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height))
        p.addLine(to: CGPoint(x: rect.width / 2, y: rect.height * 0.40))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}
