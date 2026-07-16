import SwiftUI

/// The camera body: metal top plate, leatherette skin, an inset finder —
/// an object you hold, not an app you use.
struct CameraView: View {
    @EnvironmentObject private var store: RollStore
    @ObservedObject var camera: CameraController
    let roll: Roll

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// 35mm frame: 2:3 held upright, 3:2 held wide.
    private var finderAspect: CGFloat {
        verticalSizeClass == .compact ? 3.0 / 2.0 : 2.0 / 3.0
    }

    @State private var showKitchen = false
    @State private var confirmRewind = false
    @State private var shutterFlash = false
    @State private var advanceNeeded = false

    var body: some View {
        VStack(spacing: 0) {
            topPlate
            finderSection
            controlSection
        }
        .background(Leatherette().ignoresSafeArea())
        .overlay {
            if shutterFlash {
                Color.black.ignoresSafeArea().transition(.opacity)
            }
        }
        .sheet(isPresented: $showKitchen) { KitchenView() }
        .confirmationDialog("Rewind early?", isPresented: $confirmRewind,
                            titleVisibility: .visible) {
            Button("Rewind — surrender unshot frames", role: .destructive) {
                SoundEngine.shared.play(.rewind)
                Haptics.advance()
                store.rewindEarly()
            }
            Button("Keep shooting", role: .cancel) {}
        } message: {
            Text("\(roll.shotsLeft) unshot frames go to the lab unexposed. There's no undo — that's the covenant.")
        }
    }

    // MARK: - Top plate

    private var topPlate: some View {
        HStack(spacing: 14) {
            // Rewind crank
            Button {
                if roll.honest {
                    confirmRewind = true
                } else {
                    SoundEngine.shared.play(.rewind)
                    Haptics.advance()
                    store.rewindEarly()
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.45)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(white: 0.25))
                        .frame(width: 22, height: 4)
                        .rotationEffect(.degrees(35))
                }
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            }
            .accessibilityLabel("Rewind roll")

            Spacer()

            VStack(spacing: 3) {
                Text("R E V E L A")
                    .font(Theme.display(17))
                    .foregroundStyle(Color(white: 0.28))
                    .shadow(color: .white.opacity(0.35), radius: 0.5, y: 0.8)
                HStack(spacing: 5) {
                    Circle()
                        .fill(roll.honest ? Theme.stopBath : Color(white: 0.4))
                        .frame(width: 6, height: 6)
                    Text(roll.honest ? "HONEST ROLL" : "CASUAL ROLL")
                        .font(Theme.edge(9))
                        .foregroundStyle(Color(white: 0.35))
                }
            }

            Spacer()

            // Frame counter window
            VStack(spacing: 1) {
                Text(String(format: "%02d", min(roll.shotsUsed + 1, roll.capacity)))
                    .font(Theme.edge(19))
                    .foregroundStyle(Theme.amber)
                    .contentTransition(.numericText())
                Text("of \(roll.capacity)")
                    .font(Theme.edge(8))
                    .foregroundStyle(Theme.amber.opacity(0.6))
            }
            .frame(width: 52, height: 42)
            .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(white: 0.3), lineWidth: 1))
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [Color(white: 0.88), Color(white: 0.68), Color(white: 0.58)],
                           startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(.black.opacity(0.45)).frame(height: 1.5)
                }
                .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: - Finder

    private var finderSection: some View {
        ZStack {
            if camera.isAuthorized {
                ViewfinderView(controller: camera)
            } else {
                ZStack {
                    Color(white: 0.05)
                    Text("Revela needs the lens.\nEnable camera access in Settings.")
                        .multilineTextAlignment(.center)
                        .font(Theme.edge(13))
                        .foregroundStyle(Theme.silver)
                }
            }

            // Finder vignette + bright-line frame
            RadialGradient(colors: [.clear, .black.opacity(0.42)],
                           center: .center, startRadius: 140, endRadius: 420)
                .allowsHitTesting(false)
            RoundedRectangle(cornerRadius: 1)
                .strokeBorder(Theme.paper.opacity(0.6), lineWidth: 1.2)
                .padding(18)
                .allowsHitTesting(false)

            // Stock reminder in the finder corner, like a DX window
            VStack {
                Spacer()
                HStack {
                    Text(roll.stock.name.uppercased())
                        .font(Theme.edge(10))
                        .foregroundStyle(Theme.amber.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.45), in: Capsule())
                    Spacer()
                }
                .padding(24)
            }
            .allowsHitTesting(false)
        }
        .aspectRatio(finderAspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay {
            // Bevel: dark outer, light inner — the window is *inset*.
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Color.black.opacity(0.85), lineWidth: 3)
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                .padding(3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxHeight: .infinity)
    }

    // MARK: - Controls

    private var controlSection: some View {
        VStack(spacing: 10) {
            ZStack {
                shutterButton
                    .opacity(advanceNeeded ? 0 : 1)
                if advanceNeeded {
                    WindLever {
                        withAnimation(.snappy) { advanceNeeded = false }
                    }
                }
            }
            .animation(.snappy, value: advanceNeeded)

            HStack {
                Button {
                    Haptics.detent()
                    showKitchen = true
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "refrigerator")
                            .font(.system(size: 20))
                        Text("KITCHEN")
                            .font(Theme.edge(8))
                    }
                    .foregroundStyle(Color(white: 0.55))
                }
                Spacer()
                Text(roll.isFull ? "ROLL COMPLETE" : (advanceNeeded ? "WIND TO COCK THE SHUTTER" : "READY"))
                    .font(Theme.edge(9))
                    .foregroundStyle(Color(white: 0.42))
                Spacer()
                Color.clear.frame(width: 44, height: 32)
            }
            .padding(.horizontal, 26)
        }
        .padding(.top, 6)
        .padding(.bottom, 26)
    }

    private var shutterButton: some View {
        Button {
            fire()
        } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.5)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 84, height: 84)
                Circle()
                    .fill(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 66, height: 66)
                Circle()
                    .fill(roll.isFull ? Color(white: 0.2) : Theme.stopBath)
                    .frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            }
            .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
        }
        .disabled(advanceNeeded || roll.isFull || !camera.isRunning)
        .accessibilityLabel("Shutter")
    }

    private func fire() {
        SoundEngine.shared.play(.shutter)
        Haptics.shutter()
        withAnimation(.linear(duration: 0.05)) { shutterFlash = true }
        camera.capture { capture in
            withAnimation(.linear(duration: 0.12)) { shutterFlash = false }
            guard let capture else { return }
            let updated = store.recordCapture(capture)
            if let updated {
                if updated.isFull {
                    // The roll auto-rewinds into the canister.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        SoundEngine.shared.play(.rewind)
                    }
                } else if updated.honest {
                    withAnimation(.snappy) { advanceNeeded = true }
                }
            }
        }
    }
}

/// The film-advance lever: a full rightward throw with ratchet detents.
/// No shortcut taps — the throw is the point.
struct WindLever: View {
    let onWound: () -> Void

    @State private var progress: CGFloat = 0
    @State private var lastTick = 0

    private let trackWidth: CGFloat = 230
    private let knob: CGFloat = 58

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(Color(white: 0.35), lineWidth: 1))

            Text("W I N D  ▸▸")
                .font(Theme.edge(13))
                .foregroundStyle(Theme.amber.opacity(0.85))
                .frame(maxWidth: .infinity)

            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.8), Color(white: 0.45)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: knob, height: knob)
                .overlay {
                    Image(systemName: "film")
                        .foregroundStyle(Color(white: 0.2))
                }
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                .offset(x: progress * (trackWidth - knob - 8) + 4)
        }
        .frame(width: trackWidth, height: knob + 10)
        .gesture(
            DragGesture()
                .onChanged { value in
                    progress = min(1, max(0, value.translation.width / (trackWidth - knob)))
                    let tick = Int(progress * 6)
                    if tick != lastTick {
                        lastTick = tick
                        SoundEngine.shared.play(.windTick)
                        Haptics.detent()
                    }
                }
                .onEnded { _ in
                    if progress > 0.92 {
                        SoundEngine.shared.play(.windThrow, volume: 0.8)
                        Haptics.advance()
                        onWound()
                    } else {
                        withAnimation(.spring(duration: 0.3)) { progress = 0 }
                    }
                    lastTick = 0
                }
        )
        .accessibilityLabel("Wind film advance lever")
        .accessibilityAction { onWound() }
    }
}

/// The body skin: near-black leatherette with a fine pebble texture.
struct Leatherette: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(
                            Gradient(colors: [Color(red: 0.13, green: 0.12, blue: 0.11),
                                              Color(red: 0.08, green: 0.075, blue: 0.07)]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: size.height)))
            // Deterministic pebble grain
            var seed: UInt64 = 0x1974
            func rand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 1000) / 1000
            }
            for _ in 0..<900 {
                let x = rand() * size.width
                let y = rand() * size.height
                let r = 0.6 + rand() * 1.1
                let bright = rand() > 0.5
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                    with: .color(bright ? .white.opacity(0.035) : .black.opacity(0.25)))
            }
        }
    }
}
