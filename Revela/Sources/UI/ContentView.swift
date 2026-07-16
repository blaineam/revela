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
        VStack(spacing: 18) {
            // Frame counter — a mechanical wheel that only counts up.
            Text(String(format: "%02d / %02d", roll.shotsUsed, roll.capacity))
                .font(Theme.edge(16))
                .foregroundStyle(Theme.paper)
                .contentTransition(.numericText())

            HStack(spacing: 44) {
                Spacer()

                shutterButton(roll: roll)

                // Advance lever: after each shot you wind on before the next.
                Button {
                    withAnimation(.snappy) { advanceNeeded = false }
                    Haptics.advance()
                } label: {
                    Image(systemName: "lever.horizontal.3")
                        .symbolVariant(.fill)
                        .font(.system(size: 26))
                        .foregroundStyle(advanceNeeded ? Theme.amber : Theme.silver.opacity(0.35))
                        .rotationEffect(.degrees(advanceNeeded ? 0 : 28))
                }
                .disabled(!advanceNeeded)
                .accessibilityLabel("Advance film")

                Spacer()
            }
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
        camera.capture { data in
            withAnimation(.linear(duration: 0.12)) { shutterFlash = false }
            guard let data else { return }
            if let updated = store.recordCapture(data), !updated.isFull {
                withAnimation(.snappy) { advanceNeeded = true }
            }
        }
    }
}
