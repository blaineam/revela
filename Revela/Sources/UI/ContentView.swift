import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: RollStore
    @StateObject private var camera = CameraController()

    @State private var showFridge = false
    @State private var showShelf = false
    @State private var confirmRewind = false
    @State private var shutterFlash = false
    @State private var advanceNeeded = false

    var body: some View {
        ZStack {
            Theme.darkroom.ignoresSafeArea()

            if let roll = store.currentRoll {
                cameraBody(roll: roll)
            } else {
                emptyCamera
            }

            // Shutter blink
            if shutterFlash {
                Color.black.ignoresSafeArea().transition(.opacity)
            }
        }
        .onAppear { camera.start() }
        .sheet(isPresented: $showFridge) { FridgeView() }
        .sheet(isPresented: $showShelf) { ShelfView() }
        .confirmationDialog(
            "Rewind early?",
            isPresented: $confirmRewind,
            titleVisibility: .visible
        ) {
            Button("Rewind — surrender unshot frames", role: .destructive) {
                store.rewindEarly()
                Haptics.advance()
            }
            Button("Keep shooting", role: .cancel) {}
        } message: {
            if let roll = store.currentRoll {
                Text("\(roll.shotsLeft) unshot frames go to the lab unexposed. There's no undo — that's the covenant.")
            }
        }
    }

    // MARK: - No roll loaded

    private var emptyCamera: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("REVELA")
                .font(Theme.display(44))
                .foregroundStyle(Theme.paper)
            Text("The camera is empty.")
                .font(Theme.edge(14))
                .foregroundStyle(Theme.silver)
            Button {
                showFridge = true
            } label: {
                Text("Open the fridge")
                    .font(Theme.display(18))
                    .foregroundStyle(Theme.darkroom)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(Theme.amber, in: Capsule())
            }
            Spacer()
            Button {
                showShelf = true
            } label: {
                Label("The shelf", systemImage: "tray.full")
                    .font(Theme.edge(14))
                    .foregroundStyle(Theme.amber)
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Camera with a loaded roll

    private func cameraBody(roll: Roll) -> some View {
        VStack(spacing: 0) {
            topBar(roll: roll)

            ZStack {
                if camera.isAuthorized {
                    ViewfinderView(controller: camera)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.surface)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .overlay {
                            Text("Revela needs the lens.\nEnable camera access in Settings.")
                                .multilineTextAlignment(.center)
                                .font(Theme.edge(13))
                                .foregroundStyle(Theme.silver)
                        }
                }

                // Bright-line frame
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(Theme.paper.opacity(0.55), lineWidth: 1)
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .padding(.horizontal, 26)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 8)

            bottomBar(roll: roll)
        }
    }

    private func topBar(roll: Roll) -> some View {
        HStack {
            Button {
                if roll.honest {
                    confirmRewind = true
                } else {
                    store.rewindEarly()
                }
            } label: {
                Image(systemName: "arrow.uturn.backward.circle")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.silver)
            }
            .accessibilityLabel("Rewind roll")

            Spacer()

            VStack(spacing: 2) {
                Text(roll.stock.name.uppercased())
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.amber)
                Text(roll.honest ? "HONEST ROLL" : "CASUAL ROLL")
                    .font(Theme.edge(10))
                    .foregroundStyle(roll.honest ? Theme.stopBath : Theme.silver)
            }

            Spacer()

            Button {
                showShelf = true
            } label: {
                Image(systemName: "tray.full")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.silver)
            }
            .accessibilityLabel("The shelf")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func bottomBar(roll: Roll) -> some View {
        VStack(spacing: 16) {
            // Frame counter — a mechanical wheel that only counts up.
            Text(String(format: "%02d / %02d", roll.shotsUsed, roll.capacity))
                .font(Theme.edge(16))
                .foregroundStyle(Theme.paper)
                .contentTransition(.numericText())

            ZStack {
                shutterButton(roll: roll)
                    .opacity(advanceNeeded ? 0 : 1)

                // Honest rolls wind by hand: throw the lever, feel the
                // sprockets, earn the next frame. Casual rolls auto-wind.
                if advanceNeeded {
                    WindLever {
                        withAnimation(.snappy) { advanceNeeded = false }
                    }
                }
            }
            .animation(.snappy, value: advanceNeeded)
        }
        .padding(.bottom, 30)
        .padding(.top, 16)
    }

    private func shutterButton(roll: Roll) -> some View {
        Button {
            fire(roll: roll)
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(Theme.silver, lineWidth: 3)
                    .frame(width: 76, height: 76)
                Circle()
                    .fill(advanceNeeded || roll.isFull ? Theme.surface : Theme.stopBath)
                    .frame(width: 62, height: 62)
            }
        }
        .disabled(advanceNeeded || roll.isFull || !camera.isRunning)
        .accessibilityLabel("Shutter")
    }

    private func fire(roll: Roll) {
        Haptics.shutter()
        withAnimation(.linear(duration: 0.05)) { shutterFlash = true }
        camera.capture { capture in
            withAnimation(.linear(duration: 0.12)) { shutterFlash = false }
            guard let capture else { return }
            if let updated = store.recordCapture(capture),
               !updated.isFull, updated.honest {
                withAnimation(.snappy) { advanceNeeded = true }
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

    private let trackWidth: CGFloat = 210
    private let knob: CGFloat = 54

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Theme.surface)
                .overlay(
                    Capsule().strokeBorder(Theme.amber.opacity(0.5), lineWidth: 1)
                )

            Text("WIND ▸▸")
                .font(Theme.edge(13))
                .foregroundStyle(Theme.amber.opacity(0.85))
                .frame(maxWidth: .infinity)

            Circle()
                .fill(Theme.amber)
                .frame(width: knob, height: knob)
                .overlay {
                    Image(systemName: "film")
                        .foregroundStyle(Theme.darkroom)
                }
                .offset(x: progress * (trackWidth - knob - 8) + 4)
        }
        .frame(width: trackWidth, height: knob + 8)
        .gesture(
            DragGesture()
                .onChanged { value in
                    progress = min(1, max(0, value.translation.width / (trackWidth - knob)))
                    // Sprocket detents as the film pulls through.
                    let tick = Int(progress * 6)
                    if tick != lastTick {
                        lastTick = tick
                        Haptics.detent()
                    }
                }
                .onEnded { _ in
                    if progress > 0.92 {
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
