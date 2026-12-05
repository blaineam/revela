import SwiftUI
import AVKit

/// Projector Night: the roll on the big screen. Mirror to a TV via AirPlay
/// and the whole room gets the carousel — fan hum, lamp glow, ka-chunk.
/// Tap the right side to advance, left to go back; the reel keeps its own
/// pace if you let it.
struct ProjectorView: View {
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll

    @State private var index = 0
    /// This view's own width: which half of it a tap landed in.
    @State private var viewWidth: CGFloat = 0
    @State private var lampDip = false
    @State private var autoAdvance = true
    @State private var timer: Timer?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    /// The room sequence: lights on → dim → the projector clatters awake.
    @State private var lightsDimmed = false
    @State private var projectorOn = false
    @ObservedObject private var projection = ProjectionState.shared
    /// Sound is on an AirPlay speaker but no screen is attached — the one
    /// situation that reads as "AirPlay does nothing."
    @State private var audioOnlyAirPlay = false
    @State private var showMirrorHelp = false
    /// Set the moment the room is left — the delayed "projector on" work
    /// checks it so the fan can never start after the door closes.
    @State private var left = false
    /// What's loaded in the carousel. Starts as the roll, and grows with
    /// anything carried in from the library.
    @State private var reel: [ProjectorSlide] = []
    @State private var showLibraryPicker = false
    /// Which of the BOX's own slides have been on the screen tonight —
    /// library pickups ride along but don't count toward seeing the roll.
    @State private var seenRollSlides: Set<Int> = []
    @State private var rollSlideCount = 0
    @State private var nightFiled = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The theater room: wall, warm side lamp, floor
                LinearGradient(colors: [Color(red: 0.13, green: 0.10, blue: 0.085),
                                        Color(red: 0.07, green: 0.055, blue: 0.05)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                // The side lamp pools warm light… until showtime
                RadialGradient(colors: [Color(red: 1, green: 0.75, blue: 0.45)
                                            .opacity(lightsDimmed ? 0.05 : 0.30), .clear],
                               center: .init(x: 0.08, y: 0.35),
                               startRadius: 10, endRadius: 380)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 1.2), value: lightsDimmed)

                // The projector's cone of dusty light
                if projectorOn {
                    BeamShape()
                        .fill(LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.82).opacity(0.16),
                                                      .clear],
                                             startPoint: .bottom, endPoint: .top))
                        .blur(radius: 6)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                // The projector itself, whirring on its stand
                ProjectorRig(running: projectorOn)
                    .position(x: geo.size.width * 0.5, y: geo.size.height * 0.80)
                    .allowsHitTesting(false)

                // The couch you're watching from — the room's near edge
                CouchSilhouette()
                    .frame(height: 110)
                    .frame(maxWidth: .infinity)
                    .bleedSideInsets()
                    .position(x: geo.size.width / 2, y: geo.size.height - 30)
                    .allowsHitTesting(false)

                // The screen and the remote's buttons live IN FRONT of the
                // furniture — the couch is scenery, never a control cover.
                VStack(spacing: 0) {
                    Spacer(minLength: geo.size.height * 0.05)
                    // The sheet hangs there whether the lamp is lit or not —
                    // only the PICTURE blinks during a slide change (same
                    // physics as the external screen).
                    slide
                        .animation(.easeOut(duration: 0.5), value: projectorOn)
                    Spacer()
                    if projection.externalConnected {
                        Text("· ON AIR — the TV has the picture ·")
                            .font(Theme.edge(10))
                            .foregroundStyle(Theme.stopBath)
                            .padding(.bottom, 8)
                    }
                    controls
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("projector.root")
        .statusBarHidden()
        .sheet(isPresented: $showLibraryPicker) {
            LibraryPicker { picked in
                guard !picked.isEmpty else { return }
                let wasEmpty = reel.isEmpty
                reel.append(contentsOf: picked)
                // Go straight to the first thing they brought in — nobody
                // loads a slide to keep watching the previous one.
                show(index: wasEmpty ? 0 : reel.count - picked.count, chunk: false)
                scheduleAuto()
            }
            .ignoresSafeArea()
        }
        .onAppear {
            if reel.isEmpty { reel = rollReel() }
            rollSlideCount = roll.frames.count
            show(index: 0, chunk: false)
            // Settle in: the lamp dims, then the projector clatters to life.
            DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.5)) {
                guard !left else { return }
                withAnimation { lightsDimmed = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(1.2)) {
                guard !left else { return }
                withAnimation { projectorOn = true }
                SoundEngine.shared.play(.kachunk)
                SoundEngine.shared.startLoop(.fanHum, volume: 0.5)
                Haptics.advance()
            }
            scheduleAuto()
        }
        .onDisappear {
            left = true
            SoundEngine.shared.stopLoop(.fanHum)
            timer?.invalidate()
            player?.pause()
            ProjectionState.shared.clear()
            LibraryStaging.clear()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewWidth = $0 }
        .contentShape(Rectangle())
        .onTapGesture { location in
            if location.x > viewWidth / 2 {
                advance(1)
            } else {
                advance(-1)
            }
        }
        .overlay {
            if showMirrorHelp {
                mirrorHelp
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showMirrorHelp)
    }

    /// iOS gives no button that starts Screen Mirroring for us — so the
    /// projectionist's card walks you through the one that exists.
    private var mirrorHelp: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
                .onTapGesture { showMirrorHelp = false }
            VStack(spacing: 18) {
                Text("PUT THE SHOW ON THE TV")
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.amber)
                    .accessibilityIdentifier("projector.mirrorHelp")
                VStack(alignment: .leading, spacing: 14) {
                    Label("Swipe down from the top-right corner",
                          systemImage: "arrow.down.right.circle")
                    Label("Tap Screen Mirroring", systemImage: "rectangle.on.rectangle")
                    Label("Choose your TV or Mac", systemImage: "tv")
                }
                .font(Theme.edge(12))
                .foregroundStyle(Theme.paper)
                Text("The projector takes the screen from there —\nwhite sheet, dust in the beam, the works.")
                    .font(Theme.edge(10))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.silver.opacity(0.7))
                HStack(spacing: 10) {
                    Text("reel sound only:")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.silver.opacity(0.5))
                    AirPlayButton()
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.08), in: Circle())
                }
                Button {
                    showMirrorHelp = false
                } label: {
                    Text("Back to the couch")
                        .font(Theme.edge(12))
                        .foregroundStyle(Theme.darkroom)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Theme.amber, in: Capsule())
                }
                .accessibilityIdentifier("projector.mirrorHelp.close")
            }
            .padding(28)
            .background(Color(red: 0.13, green: 0.10, blue: 0.08),
                        in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 30)
        }
    }

    private var slide: some View {
        // The pull-down screen: ALWAYS hanging there, dimmer before the
        // lamp lights; the image lives strictly INSIDE its window
        // (portrait frames letterbox, like real mounted slides) and is the
        // only thing that blinks during a slide change.
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(red: 0.93, green: 0.91, blue: 0.86))
            .aspectRatio(1.35, contentMode: .fit)
            .overlay {
                // Unlit sheet reads as dusk-gray fabric, not glowing paper.
                RoundedRectangle(cornerRadius: 8)
                    .fill(.black.opacity(projectorOn ? 0 : 0.45))
                    .animation(.easeOut(duration: 0.5), value: projectorOn)
            }
            .overlay {
                GeometryReader { win in
                    // Fit, never fill: portrait media letterboxes against
                    // the sheet (the mount hides the rest of the lamp) —
                    // cropping someone's picture is not an option.
                    Group {
                        if let slide = reel[safe: index], slide.isVideo {
                            if let player {
                                PlayerLayerView(player: player, gravity: .resizeAspect)
                            }
                        } else if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                    .frame(width: win.size.width, height: win.size.height)
                    .clipped()
                    .brightness(0.03)
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(26)
                .opacity(projectorOn && !lampDip ? 1 : 0)
                .animation(.linear(duration: 0.12), value: lampDip)
            }
            .overlay(alignment: .bottomTrailing) {
                Text(reel[safe: index]?.caption ?? "")
                    .font(Theme.edge(9))
                    .lineLimit(1)
                    .foregroundStyle(Color(white: 0.45))
                    .padding(8)
                    .opacity(projectorOn ? 1 : 0)
            }
            .padding(.horizontal, 14)
            .shadow(color: Color(red: 1, green: 0.9, blue: 0.7)
                .opacity(projectorOn ? 0.25 : 0), radius: 40)
    }

    private var controls: some View {
        HStack {
            Button {
                SoundEngine.shared.stopLoop(.fanHum)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.silver)
                    .padding(10)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Close the projector")
            .accessibilityIdentifier("projector.close")
            // Anything from the library goes in the carousel too — the
            // projector doesn't care where a picture was developed.
            Button {
                Haptics.detent()
                showLibraryPicker = true
            } label: {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.silver)
                    .padding(10)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Load photos or videos from your library")
            .accessibilityIdentifier("projector.library")
            Spacer()
            Text("\(index + 1) / \(reel.count)")
                .font(Theme.edge(12))
                .foregroundStyle(Theme.silver.opacity(0.7))
                .contentTransition(.numericText())
                .accessibilityIdentifier("projector.counter")
            Spacer()
            // Put it on the TV — the honest way
            Button {
                Haptics.detent()
                showMirrorHelp = true
            } label: {
                Image(systemName: "tv.badge.wifi")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .padding(10)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Put the show on your TV")
            .accessibilityIdentifier("projector.tv")
            Button {
                autoAdvance.toggle()
                Haptics.detent()
                scheduleAuto()
            } label: {
                Image(systemName: autoAdvance ? "pause" : "play")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(autoAdvance ? Theme.amber : Theme.silver)
                    .padding(10)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel(autoAdvance ? "Pause the slides" : "Play the slides")
            .accessibilityValue(autoAdvance ? "on" : "off")
            .accessibilityIdentifier("projector.autoAdvance")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.black.opacity(0.35), in: Capsule())
        .padding(.horizontal, 16)
        .overlay(alignment: .bottom) {
            if audioOnlyAirPlay, !projection.externalConnected {
                // They picked an AirPlay SPEAKER — teach the screen path.
                VStack(spacing: 3) {
                    Text("that route carries sound only")
                        .font(Theme.edge(10))
                        .foregroundStyle(Theme.amber)
                    Text("for the picture: Control Center → Screen Mirroring → your TV or Mac")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.silver.opacity(0.7))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                .offset(y: 34)
            }
        }
        .padding(.bottom, 22)
        .onReceive(NotificationCenter.default.publisher(
            for: AVAudioSession.routeChangeNotification)) { _ in
            updateAirPlayState()
        }
        .onAppear { updateAirPlayState() }
    }

    private func updateAirPlayState() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        audioOnlyAirPlay = outputs.contains { $0.portType == .airPlay }
            && !ProjectionState.shared.externalConnected
    }

    private func advance(_ direction: Int) {
        guard !reel.isEmpty else { return }
        let next = (index + direction + reel.count) % reel.count
        SoundEngine.shared.play(.kachunk)
        Haptics.advance()
        withAnimation(.linear(duration: 0.12)) { lampDip = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.22)) {
            show(index: next, chunk: false)
            withAnimation(.linear(duration: 0.15)) { lampDip = false }
        }
        scheduleAuto()
    }

    /// A projector night counts once every slide the box came with has been
    /// up on the screen — first to last, in whatever order you got there.
    private func noteSlideSeen(_ i: Int) {
        guard !nightFiled, rollSlideCount > 0, i < rollSlideCount else { return }
        seenRollSlides.insert(i)
        guard seenRollSlides.count >= rollSlideCount else { return }
        nightFiled = true
        Ledger.shared.record(.projectorRunCompleted)
    }

    /// The roll, as slides. Library pickups get appended to this.
    private func rollReel() -> [ProjectorSlide] {
        roll.frames.map { frame in
            ProjectorSlide(
                id: frame.id,
                url: store.developedURL(roll, frame: frame),
                isVideo: frame.isVideo,
                caption: "\(roll.stock.name) · \(frame.index)")
        }
    }

    private func show(index newIndex: Int, chunk: Bool) {
        index = newIndex
        noteSlideSeen(newIndex)
        image = nil
        player?.pause()
        player = nil
        guard let slide = reel[safe: newIndex] else { return }
        if slide.isVideo {
            let p = AVPlayer(url: slide.url)
            p.isMuted = false
            p.allowsExternalPlayback = true
            p.usesExternalPlaybackWhileExternalScreenIsActive = true
            p.play()
            player = p
            ProjectionState.shared.show(image: nil, player: p, caption: slide.caption)
        } else {
            let url = slide.url
            Task {
                let scale = displayScale
                let loaded = await Task.detached {
                    ImageLoading.downsampled(url: url, maxDimension: 2200, displayScale: scale)
                }.value
                image = loaded
                ProjectionState.shared.show(image: loaded, player: nil,
                                            caption: slide.caption)
            }
        }
    }

    /// How long each slide holds before the projector advances itself.
    private static var slideSeconds: TimeInterval {
        #if DEBUG
        // The UI tests step the slides themselves — never under their feet.
        if UITestMode.isOn { return 600 }
        #endif
        return 7
    }

    private func scheduleAuto() {
        timer?.invalidate()
        guard autoAdvance else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.slideSeconds, repeats: true) { _ in
            DispatchQueue.main.async {
                // Let a movie scene finish its own show
                if let slide = reel[safe: index], slide.isVideo { return }
                advance(1)
            }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}


/// The system AirPlay route picker, dressed for the dark.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.activeTintColor = UIColor(red: 0.94, green: 0.65, blue: 0.24, alpha: 1)
        picker.tintColor = UIColor(white: 0.78, alpha: 1)
        picker.prioritizesVideoDevices = true
        return picker
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}


/// Bare AVPlayerLayer — playback with no system controls to collide with.
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var gravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = gravity
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}


/// The projector's light, spreading from the lens to the screen.
private struct BeamShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let lens = CGPoint(x: rect.width * 0.5, y: rect.height * 0.83)
        p.move(to: lens)
        p.addLine(to: CGPoint(x: rect.width * 0.16, y: rect.height * 0.10))
        p.addLine(to: CGPoint(x: rect.width * 0.84, y: rect.height * 0.10))
        p.closeSubpath()
        return p
    }
}

/// A little slide projector on its stand, reels turning.
private struct ProjectorRig: View {
    let running: Bool
    @State private var spin = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.16)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 92, height: 44)
                // The carousel on top
                Circle()
                    .stroke(Color(white: 0.38), lineWidth: 5)
                    .frame(width: 34, height: 34)
                    .overlay {
                        ForEach(0..<8, id: \.self) { i in
                            Rectangle().fill(Color(white: 0.42))
                                .frame(width: 1.6, height: 8)
                                .offset(y: -13)
                                .rotationEffect(.degrees(Double(i) * 45))
                        }
                    }
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(running
                               ? .linear(duration: 14).repeatForever(autoreverses: false)
                               : .default, value: spin)
                    .offset(y: -26)
                // The lens, glowing when running
                Circle()
                    .fill(running ? Color(red: 1, green: 0.95, blue: 0.8) : Color(white: 0.1))
                    .frame(width: 12, height: 12)
                    .shadow(color: running ? Color(red: 1, green: 0.9, blue: 0.6).opacity(0.9) : .clear,
                            radius: 8)
                    .offset(x: 34, y: -6)
            }
            // The stand
            Rectangle().fill(Color(white: 0.14)).frame(width: 6, height: 26)
            RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.18))
                .frame(width: 44, height: 5)
        }
        .onAppear { spin = true }
        .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
    }
}

/// The back of the couch, between you and the show.
private struct CouchSilhouette: View {
    var body: some View {
        ZStack(alignment: .top) {
            // Backrest with cushion seams
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.13, blue: 0.11),
                                              Color(red: 0.10, green: 0.08, blue: 0.07)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 120)
                .padding(.horizontal, 8)
                .overlay {
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(.black.opacity(0.35), lineWidth: 1.5)
                                .padding(6)
                        }
                    }
                    .padding(.horizontal, 22)
                }
            // Armrests
            HStack {
                Capsule().fill(Color(red: 0.14, green: 0.11, blue: 0.095))
                    .frame(width: 34, height: 96)
                Spacer()
                Capsule().fill(Color(red: 0.14, green: 0.11, blue: 0.095))
                    .frame(width: 34, height: 96)
            }
            .offset(y: -6)
        }
    }
}
