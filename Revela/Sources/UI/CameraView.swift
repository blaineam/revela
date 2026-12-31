import SwiftUI
import AVFoundation

/// The camera body: metal top plate, leatherette skin, an inset finder —
/// an object you hold, not an app you use.
struct CameraView: View {
    @EnvironmentObject private var store: RollStore
    @ObservedObject var camera: CameraController
    let roll: Roll

    /// The studio sheet is NOT private state: the lab has to be able to see
    /// it and stand it down before presenting itself. See LabRouter.open().
    @ObservedObject private var lab = LabRouter.shared
    @State private var confirmRewind = false
    @State private var shutterProgress: Double = 0
    @State private var advanceNeeded = false
    @State private var recPulse = false
    @State private var recordingStart: Date?

    var body: some View {
        GeometryReader { geo in
            let inset = max(geo.safeAreaInsets.trailing, WindowInsets.trailing)
            let extra = Self.trailingStatusExtra(reportedInset: inset)
            let layout = Self.controlLayout(canvas: geo.size, trailingInset: inset)
            // Whatever the OS draws down the trailing edge (Duo cutout, clock,
            // Wi-Fi ring) is kept clear: only backgrounds bleed under it.
            VStack(spacing: 0) {
                topPlate(trailingExtra: extra)
                if layout == .fullTrailing {
                    HStack(spacing: 0) {
                        GeometryReader { slot in
                            finderSection(fitting: slot.size)
                                .frame(width: slot.size.width, height: slot.size.height)
                        }
                        trailingControlColumn(withShutter: true, width: 124, top: 14, compactBadge: false)
                    }
                    .padding(.trailing, extra)
                    .overlay(alignment: .bottom) {
                        // The 230pt wind throw can't live in the slim column:
                        // it rides along the bottom of the finder instead.
                        if advanceNeeded {
                            WindLever {
                                withAnimation(.snappy) { advanceNeeded = false }
                            }
                            .padding(.bottom, 18)
                            .transition(.opacity)
                        }
                    }
                    .animation(.snappy, value: advanceNeeded)
                } else if layout == .bottomBar {
                    // An ordinary phone held upright: nothing runs down the
                    // trailing edge, so the finder is centred across the full
                    // width with the controls in a bar below it.
                    GeometryReader { slot in
                        finderSection(fitting: slot.size)
                            .frame(width: slot.size.width, height: slot.size.height)
                    }
                    controlSection
                } else {
                    // The folded Duo: the group hangs in
                    // the strip the status stack occupies, BELOW it and flush
                    // to the glass; the finder takes everything to its left.
                    let colW = Self.compactColumnWidth
                    HStack(spacing: 0) {
                        GeometryReader { slot in
                            finderSection(fitting: slot.size)
                                .frame(width: slot.size.width, height: slot.size.height)
                        }
                        trailingControlColumn(
                            withShutter: false, width: colW,
                            top: Self.statusClearTop(reportedInset: inset, topInset: geo.safeAreaInsets.top),
                            compactBadge: true)
                            .padding(.trailing, -inset)
                    }
                    // Shutter and wind lever ride low, by the bottom edge.
                    shutterZone
                        .padding(.top, 2)
                        .padding(.bottom, 2)
                        .padding(.trailing, extra)
                }
            }
        }
        .background(Leatherette().ignoresSafeArea().bleedSideInsets())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.root")

        .onAppear {
            camera.start()
            // Scenes always land here — including reels that auto-stop at
            // the end of the film while the finger is still down.
            camera.onSceneFinished = { url in
                handleScene(url: url)
            }
        }
        .onDisappear { camera.stop() }
        .sheet(isPresented: $lab.studioOpen,
               onDismiss: { LabRouter.shared.studioDidDismiss() }) {
            KitchenView().environmentObject(store)
        }
        .confirmationDialog("Rewind early?", isPresented: $confirmRewind,
                            titleVisibility: .visible) {
            Button("Rewind — surrender unshot frames", role: .destructive) {
                Haptics.advance()
                store.rewindEarly()   // the mail-off ritual carries the sound
            }
            Button("Keep shooting", role: .cancel) {}
        } message: {
            Text("\(roll.shotsLeft) unshot frames go to the lab unexposed. There's no undo — that's the covenant.")
        }
    }

    /// Wide canvases (the Duo opened, iPad, a phone held sideways) put the
    /// shutter and its companions in a column on the trailing edge, under
    /// the right thumb, and let the finder fill the leading side. Narrow
    /// portrait canvases keep the bottom control bar.
    /// The OS status column on iPhone Duo is drawn ~76pt wide but reported as
    /// a smaller inset; keep controls clear of the larger of the two.
    static let statusColumnWidth: CGFloat = 84   // ~76pt drawn + a gap

    /// Slim control column used on phone-shaped canvases.
    static let compactColumnWidth: CGFloat = 76
    /// Bottom of the Duo's cutout + clock + Wi-Fi ring, from the screen top.
    static let statusBlockBottom: CGFloat = 232
    private static let plateHeight: CGFloat = 64

    /// Top padding that starts the trailing group just below the status
    /// block when one is reported; ordinary spacing otherwise.
    static func statusClearTop(reportedInset: CGFloat, topInset: CGFloat) -> CGFloat {
        reportedInset > 0 ? max(14, statusBlockBottom - plateHeight - topInset) : 14
    }

    /// Extra trailing padding needed beyond the reported inset (0 when none).
    static func trailingStatusExtra(reportedInset: CGFloat) -> CGFloat {
        reportedInset > 0 ? max(0, statusColumnWidth - reportedInset) : 0
    }

    /// The finder's frame: 2:3 film aspect, fully inside `available` with
    /// even margins (12 each side, 14 top and bottom).
    static func finderSize(available: CGSize) -> CGSize {
        let w = max(0, available.width - 24), h = max(0, available.height - 28)
        let fw = min(w, h * 2 / 3)
        return CGSize(width: fw, height: fw * 1.5)
    }

    enum ControlLayout { case fullTrailing, indicatorsTrailing, bottomBar }

    /// `trailingInset` is what the OS keeps for itself down the trailing edge.
    /// Only the folded Duo has one on an upright, phone-shaped canvas.
    static func controlLayout(canvas: CGSize, trailingInset: CGFloat) -> ControlLayout {
        if controlsOnTrailingEdge(canvas: canvas) { return .fullTrailing }
        return trailingInset > 0 ? .indicatorsTrailing : .bottomBar
    }

    static func controlsOnTrailingEdge(canvas: CGSize) -> Bool {
        if canvas.width > canvas.height * 1.1 { return true }
        return min(canvas.width, canvas.height) >= 600
    }

    // MARK: - Top plate

    private func topPlate(trailingExtra: CGFloat) -> some View {
        HStack(spacing: 14) {
            // Rewind crank
            Button {
                if roll.honest {
                    confirmRewind = true
                } else {
                    SoundEngine.shared.playRewind(frames: roll.shotsUsed)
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
            .accessibilityIdentifier("camera.rewind")

            Spacer()

            VStack(spacing: 3) {
                Text("R E V E L A")
                    .font(Theme.display(17))
                    .foregroundStyle(Color(white: 0.28))
                    .shadow(color: .white.opacity(0.35), radius: 0.5, y: 0.8)
                HStack(spacing: 5) {
                    Circle()
                        .fill(camera.isRecording ? Theme.stopBath
                              : (roll.honest ? Theme.stopBath : Color(white: 0.4)))
                        .frame(width: 6, height: 6)
                        .opacity(camera.isRecording ? (recPulse ? 1 : 0.25) : 1)
                    Text(camera.isRecording ? "SCENE ROLLING"
                         : (roll.honest ? "HONEST ROLL" : "CASUAL ROLL"))
                        .font(Theme.edge(9))
                        .foregroundStyle(camera.isRecording ? Theme.stopBath : Color(white: 0.35))
                        .accessibilityIdentifier("camera.mode")
                }
            }

            Spacer()

            // Frame counter window (reels count seconds instead)
            VStack(spacing: 1) {
                if roll.reelSeconds != nil {
                    TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                        let live = camera.isRecording
                            ? max(0, roll.remainingSeconds
                                  - timeline.date.timeIntervalSince(recordingStart ?? timeline.date))
                            : roll.remainingSeconds
                        let secs = Int(live.rounded())
                        Text(String(format: "%d:%02d", secs / 60, secs % 60))
                            .font(Theme.edge(15))
                            .foregroundStyle(camera.isRecording ? Theme.stopBath : Theme.amber)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("camera.counter")
                    }
                    Text("left")
                        .font(Theme.edge(8))
                        .foregroundStyle(Theme.amber.opacity(0.6))
                        .accessibilityIdentifier("camera.counterTotal")
                } else {
                    Text(String(format: "%02d", min(roll.shotsUsed + 1, roll.capacity)))
                        .font(Theme.edge(19))
                        .foregroundStyle(Theme.amber)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("camera.counter")
                    Text("of \(roll.capacity)")
                        .font(Theme.edge(8))
                        .foregroundStyle(Theme.amber.opacity(0.6))
                        .accessibilityIdentifier("camera.counterTotal")
                }
            }
            .tiltRotated()
            .frame(width: 52, height: 42)
            .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(white: 0.3), lineWidth: 1))
        }
        .padding(.leading, 18)
        .padding(.trailing, 18 + trailingExtra)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [Color(white: 0.88), Color(white: 0.68), Color(white: 0.58)],
                           startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(.black.opacity(0.45)).frame(height: 1.5)
                }
                .ignoresSafeArea(.container, edges: [.top, .horizontal])
                .bleedSideInsets()
        )
    }

    // MARK: - Finder

    @ViewBuilder
    private func finderSection(fitting available: CGSize) -> some View {
        let box = Self.finderSize(available: available)
        ZStack {
            #if targetEnvironment(simulator)
            // The simulator has no sensor: stand in a believable scene so
            // screenshot renders (Monkr) show a working finder.
            Image("FinderDemo")
                .resizable()
                .scaledToFill()
                .allowsHitTesting(false)
            #else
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
            #endif

            // The shutter closes over the FINDER, like a shutter would —
            // an iris of blades, not a blackout.
            IrisShutter(progress: shutterProgress)
                .allowsHitTesting(false)

            // Finder vignette + bright-line frame
            RadialGradient(colors: [.clear, .black.opacity(0.42)],
                           center: .center, startRadius: 140, endRadius: 420)
                .allowsHitTesting(false)
            RoundedRectangle(cornerRadius: 1)
                .strokeBorder(Theme.paper.opacity(0.6), lineWidth: 1.2)
                .padding(18)
                .allowsHitTesting(false)

        }
        // The body never re-layouts: hold the camera sideways and this same
        // window becomes your 3:2 landscape frame. Captures stay gravity-
        // correct via the rotation coordinator.
        .frame(width: box.width, height: box.height)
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

    private var shutterZone: some View { shutterZone(leverInline: true) }

    private func shutterZone(leverInline: Bool) -> some View {
        ZStack {
            shutterButton
                .opacity(advanceNeeded && leverInline ? 0 : 1)
            if advanceNeeded && leverInline {
                WindLever {
                    withAnimation(.snappy) { advanceNeeded = false }
                }
            }
        }
        .animation(.snappy, value: advanceNeeded)
    }

    private var studioButton: some View {
        Button {
            Haptics.detent()
            lab.studioOpen = true
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "refrigerator")
                    .font(.system(size: 20))
                Text("STUDIO")
                    .font(Theme.edge(8))
            }
            .foregroundStyle(Color(white: 0.55))
            .tiltRotated()
        }
        .accessibilityIdentifier("camera.studio")
    }

    /// Flash for low-light film: off, auto, on.
    private var flashButton: some View {
        Button {
            Haptics.detent()
            switch camera.flashMode {
            case .off: camera.flashMode = .auto
            case .auto: camera.flashMode = .on
            default: camera.flashMode = .off
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: camera.flashMode == .off
                      ? "bolt.slash"
                      : camera.flashMode == .auto ? "bolt.badge.automatic" : "bolt.fill")
                    .font(.system(size: 18))
                Text(camera.flashMode == .off ? "FLASH"
                     : camera.flashMode == .auto ? "AUTO" : "ON")
                    .font(Theme.edge(8))
            }
            .foregroundStyle(camera.flashMode == .off
                             ? Color(white: 0.55) : Theme.amber)
            .tiltRotated()
        }
        .accessibilityIdentifier("camera.flash")
    }

    private var statusText: some View {
        Text(statusLine)
            .font(Theme.edge(9))
            .foregroundStyle(Color(white: 0.42))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("camera.status")
    }

    /// The DX window lives with the controls — never over the finder.
    private func stockBadge(compact: Bool) -> some View {
        Text(roll.stock.name.uppercased())
            .font(Theme.edge(9))
            .foregroundStyle(Theme.amber.opacity(0.9))
            .lineLimit(compact ? 2 : 1)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: compact ? 10 : 14))
            .tiltRotated()
            .frame(width: compact ? 68 : 84, height: compact ? 40 : 44)
            .accessibilityIdentifier("camera.stock")
    }

    /// Upright phone: the shutter (or the wind lever) by the thumb, and one
    /// row of buttons and indicators under it.
    private var controlSection: some View {
        VStack(spacing: 10) {
            shutterZone

            HStack {
                studioButton
                Spacer()
                flashButton
                Spacer()
                statusText
                Spacer()
                stockBadge(compact: false)
            }
            .padding(.horizontal, 26)
        }
        .padding(.top, 6)
        .padding(.bottom, 26)
    }

    /// Wide layout: shutter at the thumb's height, indicators above and
    /// below it, all inside the trailing safe area.
    private func trailingControlColumn(withShutter: Bool, width: CGFloat, top: CGFloat,
                                       compactBadge: Bool) -> some View {
        VStack(spacing: 16) {
            // One tidy group, top of the column.
            stockBadge(compact: compactBadge)
            statusText
            flashButton
            studioButton
            Spacer(minLength: 0)
            if withShutter {
                shutterZone(leverInline: false)
                Spacer(minLength: 0)
            }
        }
        .frame(width: width)
        .padding(.top, top)
        .padding(.bottom, 14)
        .padding(.trailing, withShutter ? 8 : 0)
    }

    private var shutterButton: some View {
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
                .frame(width: camera.isRecording ? 34 : 22,
                       height: camera.isRecording ? 34 : 22)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                .animation(.spring(duration: 0.3), value: camera.isRecording)
        }
        .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
        .opacity(advanceNeeded || roll.isFull || !camera.isRunning ? 0.55 : 1)
        // Tap = a frame. Hold = a scene, until you let go.
        .onTapGesture { fire() }
        .gesture(
            LongPressGesture(minimumDuration: 0.35)
                .onEnded { _ in startScene() }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onEnded { _ in
                    if camera.isRecording { stopScene() }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shutter — tap for a frame, hold for a scene")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("camera.shutter")
    }

    private func startScene() {
        guard !advanceNeeded, !roll.isFull, camera.isRunning, !camera.isRecording else { return }
        let fps: Int32 = roll.stock.id == "motion8" ? 18 : 24
        let maxSeconds = roll.reelSeconds != nil
            ? max(1, roll.remainingSeconds) : 30
        camera.startRecording(fps: fps, withAudio: roll.audioMode == .vinyl,
                              maxSeconds: maxSeconds)
        recordingStart = Date()
        SoundEngine.shared.startLoop(.cineRun, volume: 0.55)
        Haptics.shutter()
        recPulse = false
        withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
            recPulse = true
        }
    }

    private func stopScene() {
        SoundEngine.shared.stopLoop(.cineRun)
        camera.stopRecording { _ in }   // delivery happens via onSceneFinished
        Haptics.advance()
    }

    private func handleScene(url: URL) {
        SoundEngine.shared.stopLoop(.cineRun)
        Task { @MainActor in
            let asset = AVURLAsset(url: url)
            let duration = (try? await asset.load(.duration).seconds) ?? 0
            if let updated = store.recordVideo(from: url, duration: duration) {
                if updated.isFull {
                    if !updated.honest {
                        SoundEngine.shared.playRewind(frames: updated.shotsUsed)
                    }
                } else if updated.honest, updated.reelSeconds == nil {
                    withAnimation(.snappy) { advanceNeeded = true }
                }
            }
        }
    }

    private var statusLine: String {
        if roll.isFull { return roll.reelSeconds != nil ? "REEL COMPLETE" : "ROLL COMPLETE" }
        if camera.isRecording { return "FILMING" }
        if roll.reelSeconds != nil { return "HOLD THE SHUTTER TO FILM" }
        if advanceNeeded { return "WIND TO COCK THE SHUTTER" }
        return "READY"
    }

    private func fire() {
        // A motion reel has no stills in it — the shutter is a trigger.
        guard roll.reelSeconds == nil else {
            Haptics.detent()
            return
        }
        SoundEngine.shared.play(.shutter)
        Haptics.shutter()
        withAnimation(.easeIn(duration: 0.07)) { shutterProgress = 1 }
        camera.capture { capture in
            withAnimation(.easeOut(duration: 0.14)) { shutterProgress = 0 }
            guard let capture else { return }
            let updated = store.recordCapture(capture)
            if let updated {
                if updated.isFull {
                    // Honest rolls get the full mail-off ritual; casual rolls
                    // just rewind into the canister.
                    if !updated.honest {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            SoundEngine.shared.playRewind(frames: updated.shotsUsed)
                        }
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
                    if lastTick == 0, progress == 0 { Haptics.beginSlide() }
                    progress = min(1, max(0, value.translation.width / (trackWidth - knob)))
                    // Film drag resistance rises through the throw
                    Haptics.updateSlide(intensity: 0.15 + Float(progress) * 0.45,
                                        sharpness: 0.35)
                    let tick = Int(progress * 6)
                    if tick != lastTick {
                        lastTick = tick
                        SoundEngine.shared.play(.windTick)
                        Haptics.detent()
                    }
                }
                .onEnded { _ in
                    Haptics.endSlide()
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wind film advance lever")
        .accessibilityIdentifier("camera.windLever")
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


/// Six blades closing over the finder: a black field with a shrinking
/// hexagonal aperture cut out of it.
struct IrisShutter: View, Animatable {
    var progress: Double   // 0 = open, 1 = fully closed

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let maxR = sqrt(w * w + h * h) / 2 * 1.02
            let r = maxR * (1 - progress)
            Path { p in
                p.addRect(CGRect(x: 0, y: 0, width: w, height: h))
                var hole = Path()
                let c = CGPoint(x: w / 2, y: h / 2)
                for i in 0..<6 {
                    // The blades rotate slightly as they close, like real ones
                    let a = (Double(i) / 6) * 2 * .pi + progress * 0.5
                    let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r,
                                     y: c.y + CGFloat(sin(a)) * r)
                    if i == 0 { hole.move(to: pt) } else { hole.addLine(to: pt) }
                }
                hole.closeSubpath()
                p.addPath(hole)
            }
            .fill(Color.black, style: FillStyle(eoFill: true))
        }
        .opacity(progress > 0.01 ? 1 : 0)
    }
}
