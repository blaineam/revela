import SwiftUI
import AVKit
import UIKit

/// A box of prints on the table. Flick the top print and it slides off and
/// tucks in at the back of the stack (looped); pinch the top print to zoom
/// and pan; the button in the top corner boxes everything back up.
struct PhotoStackView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll
    /// Set when presented as an in-place overlay over the shelf.
    var onDone: (() -> Void)? = nil

    @State private var order: [Frame] = []
    @State private var flipped = 0
    @State private var dragOffset: CGSize = .zero
    @State private var showProjector = false
    @State private var boxingUp = false
    @State private var lidOn = false
    @State private var confirmToss = false

    // Inline zoom on the top print
    @State private var zoomScale: CGFloat = 1
    @State private var lastZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The shelf is still there, just out of focus — the prints
                // came OUT of a box in this room, not to another screen.
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.25))
                    .ignoresSafeArea()

                VStack(spacing: 18) {
                    header

                    ZStack {
                        let visible = Array(order.suffix(5).enumerated())
                        ForEach(visible, id: \.element.id) { pair in
                            let (i, frame) = pair
                            let isTop = frame.id == order.last?.id
                            PrintView(roll: roll, frame: frame, isTop: isTop)
                                .rotationEffect(.degrees(jitter(frame)))
                                .offset(y: CGFloat(visible.count - 1 - i) * -3)
                                .scaleEffect(isTop ? zoomScale : 1)
                                .offset(isTop ? pan : .zero)
                                .offset(isTop ? dragOffset : .zero)
                                .rotationEffect(isTop && zoomScale <= 1.02
                                                ? .degrees(Double(dragOffset.width) / 26) : .zero)
                                .zIndex(Double(i))
                                .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                                .gesture(isTop ? topPrintGestures(frame) : nil)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(roll.stock.name), frame \(frame.index)")
                                .accessibilityValue(frame.isVideo ? "film" : "print")
                                .accessibilityIdentifier(isTop ? "stack.top" : "stack.print")
                        }
                    }
                    .frame(maxHeight: .infinity)
                    // Boxing up: the prints shrink down INTO the box below
                    .scaleEffect(boxingUp ? 0.16 : 1)
                    .offset(y: boxingUp ? geo.size.height * 0.12 : 0)
                    .opacity(boxingUp ? 0 : 1)

                    Text(zoomScale > 1.02
                         ? "drag to pan · pinch out to set it down"
                         : "flick to the next print · pinch to look closer")
                        .font(Theme.edge(11))
                        .foregroundStyle(Theme.silver.opacity(0.55))
                        .padding(.bottom, 22)
                }
            }

            // The box itself, waiting to receive them
            if boxingUp {
                BoxUpBox(lidOn: lidOn)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.62)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Corner tools: the bin far left, the rotate far right —
            // never neighbors with anything destructive.
            if !boxingUp {
                Button {
                    confirmToss = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.stopBath.opacity(0.85))
                        .padding(10)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel("Toss this print")
                .accessibilityIdentifier("stack.toss")
                .position(x: 40, y: geo.size.height - 54)

                Button {
                    guard let top = order.last else { return }
                    SoundEngine.shared.play(.windTick, volume: 0.7)
                    Haptics.detent()
                    store.rotateFrame(rollID: roll.id, frameID: top.id)
                } label: {
                    Image(systemName: "rotate.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.silver)
                        .padding(10)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel("Rotate this print")
                .accessibilityIdentifier("stack.rotate")
                .position(x: geo.size.width - 40, y: geo.size.height - 54)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stack.root")
        .onAppear {
            order = roll.frames
            SoundEngine.shared.play(.boxOpen)
        }
        .fullScreenCover(isPresented: $showProjector) {
            ProjectorView(roll: roll)
                .environmentObject(store)
        }
        .confirmationDialog("Toss this print?", isPresented: $confirmToss,
                            titleVisibility: .visible) {
            Button("Delete here and from Photos", role: .destructive) {
                tossTopPrint(alsoLibrary: true)
            }
            Button("Delete from Revela only", role: .destructive) {
                tossTopPrint(alsoLibrary: false)
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("The top print goes in the bin. Photos deletion asks the system for one more confirmation.")
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
    }

    private var header: some View {
        HStack {
            // Box them back up
            Button {
                boxUp()
            } label: {
                Image(systemName: "archivebox")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.silver)
                    .padding(10)
                    .background(.black.opacity(0.35), in: Circle())
            }
            .accessibilityLabel("Box the prints up")
            .accessibilityIdentifier("stack.boxUp")
            Spacer()
            VStack(spacing: 2) {
                Text(roll.stock.name.uppercased())
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.amber)
                    .accessibilityIdentifier("stack.stock")
                Text("\(min(flipped % max(order.count, 1) + 1, order.count)) / \(order.count)")
                    .font(Theme.edge(11))
                    .foregroundStyle(Theme.silver)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("stack.counter")
            }
            Spacer()
            Button {
                Haptics.detent()
                showProjector = true
            } label: {
                Image(systemName: "tv")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .padding(10)
                    .background(.black.opacity(0.35), in: Circle())
            }
            .accessibilityLabel("Projector night")
            .accessibilityIdentifier("stack.projector")
        }
        .padding(.leading, 20)
        .clearOfStatusColumn(reachesEdge: true, base: 20)
        .padding(.top, 18 + Self.topInset)
    }

    /// Presented as an overlay, the view spans the notch — respect it.
    private static var topInset: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .keyWindow?.safeAreaInsets.top ?? 0
    }

    private func close() {
        if let onDone {
            withAnimation(.easeOut(duration: 0.25)) { onDone() }
        } else {
            dismiss()
        }
    }

    private func tossTopPrint(alsoLibrary: Bool) {
        guard let top = order.last else { return }
        SoundEngine.shared.play(.photoFlip, volume: 0.5)
        Haptics.shutter()
        store.deleteFrame(rollID: roll.id, frameID: top.id, alsoLibrary: alsoLibrary)
        withAnimation(.spring(duration: 0.3)) {
            order.removeAll { $0.id == top.id }
        }
        if order.isEmpty { close() }
    }

    private func boxUp() {
        SoundEngine.shared.play(.photoFlip, volume: 0.5)
        Haptics.advance()
        withAnimation(.spring(duration: 0.42, bounce: 0.12)) { boxingUp = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.4)) {
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) { lidOn = true }
            SoundEngine.shared.play(.fridgeClose, volume: 0.55)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.85)) { close() }
    }

    private func jitter(_ frame: Frame) -> Double {
        let h = abs(frame.id.hashValue % 100)
        return (Double(h) / 100.0 - 0.5) * 5.0
    }

    // MARK: Top print: pinch to zoom, pan while zoomed, flick otherwise

    private func topPrintGestures(_ frame: Frame) -> some Gesture {
        let magnify = MagnificationGesture()
            .onChanged { value in
                zoomScale = min(5, max(0.85, lastZoom * value))
            }
            .onEnded { _ in
                if zoomScale < 1.08 {
                    withAnimation(.spring(duration: 0.3)) {
                        zoomScale = 1; pan = .zero
                    }
                    lastZoom = 1; lastPan = .zero
                } else {
                    lastZoom = zoomScale
                }
            }

        let drag = DragGesture(coordinateSpace: .global)
            .onChanged { value in
                if zoomScale > 1.02 {
                    pan = CGSize(width: lastPan.width + value.translation.width,
                                 height: lastPan.height + value.translation.height)
                } else {
                    dragOffset = value.translation
                }
            }
            .onEnded { value in
                if zoomScale > 1.02 {
                    lastPan = pan
                } else if abs(value.translation.width) > 110
                            || abs(value.predictedEndTranslation.width) > 260 {
                    sendToBack(frame, direction: value.translation.width >= 0 ? 1 : -1)
                } else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.4)) {
                        dragOffset = .zero
                    }
                }
            }

        return magnify.simultaneously(with: drag)
    }

    private func sendToBack(_ frame: Frame, direction: CGFloat) {
        SoundEngine.shared.play(.photoFlip)
        Haptics.advance()
        withAnimation(.easeIn(duration: 0.16)) {
            dragOffset = CGSize(width: direction * 560, height: dragOffset.height * 1.4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.17)) {
            if let idx = order.lastIndex(where: { $0.id == frame.id }) {
                let f = order.remove(at: idx)
                order.insert(f, at: 0)
            }
            dragOffset = .zero
            flipped += 1
        }
    }
}

/// One print: white border, image, a penciled caption on the bottom margin.
///
/// The lab prints every frame on landscape paper — portrait shots lie on
/// their side in the box, exactly like real prints. When a portrait print
/// reaches the top of the stack it turns upright in your hand, and lies back
/// down as it's tucked away.
struct PrintView: View {
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    var isTop: Bool = false
    @State private var image: UIImage?
    @State private var isPortrait = false

    private let paperWidth: CGFloat = 330
    private var imageWidth: CGFloat { paperWidth - 20 }
    private var imageHeight: CGFloat { imageWidth * 2 / 3 }

    var body: some View {
        Group {
            if frame.isVideo {
                // A movie scene is a STRIP of cinema film, not a print:
                // dark base, sprocket rails ratcheting past while it plays,
                // edge print down the margin — and never rotated (rotating
                // the card was what laid a correctly-upright video on its
                // side).
                FilmStripCard(url: store.videoURL(roll, index: frame.index),
                              stock: roll.stock, poster: image,
                              isTop: isTop, width: paperWidth)
                    // Rotation rewrites the file in place — the player must
                    // be rebuilt or it keeps the old item's open fd forever.
                    .id(store.frameTick[frame.id] ?? 0)
            } else {
                stillCard
            }
        }
        .rotationEffect(.degrees(!frame.isVideo && isPortrait && isTop ? 90 : 0))
        .animation(.spring(duration: 0.45, bounce: 0.2), value: isTop)
        .task(id: store.frameTick[frame.id] ?? 0) {
            let url = store.developedURL(roll, frame: frame)
            let isVideo = frame.isVideo
            let scale = displayScale
            let loaded = await Task.detached {
                isVideo ? await ImageLoading.videoPoster(url: url, maxDimension: 700)
                        : ImageLoading.downsampled(url: url, maxDimension: 700, displayScale: scale)
            }.value
            if let loaded {
                image = loaded
                isPortrait = loaded.size.height > loaded.size.width
            }
        }
    }

    private var stillCard: some View {
        VStack(spacing: 0) {
            ZStack {
                Rectangle().fill(Color(white: 0.12))
                if let image {
                    if isPortrait {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: imageHeight, height: imageWidth)
                            .clipped()
                            .rotationEffect(.degrees(-90))
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                } else {
                    ProgressView().tint(Theme.amber)
                }
            }
            .frame(width: imageWidth, height: imageHeight)
            .clipped()

            HStack {
                Text("\(roll.stock.name)  ·  fr. \(frame.index)")
                Spacer()
                Text(frame.capturedAt.formatted(.dateTime.month(.abbreviated).day().year()))
            }
            .font(.custom("Noteworthy-Bold", size: 10))
            .foregroundStyle(Color(red: 0.45, green: 0.42, blue: 0.38))
            .padding(.horizontal, 4)
            .padding(.top, 7)
            .padding(.bottom, 2)
        }
        .padding(10)
        .background(Color(red: 0.96, green: 0.95, blue: 0.91))
        .frame(width: paperWidth)
    }
}

/// The playhead the strip and the scrubber share. Manual loop (no
/// AVPlayerLooper) so the scrub head can grab the film anywhere.
@MainActor
final class ReelPlayback: ObservableObject {
    @Published var progress: Double = 0
    @Published var playing = false
    @Published var scrubbing = false
    fileprivate weak var player: AVPlayer?

    func toggle() {
        guard let player else { return }
        if playing { player.pause() } else { player.play() }
        playing.toggle()
    }

    /// Press-and-hold parks the film in the gate; release rolls it again.
    private var holding = false

    func holdPause() {
        guard playing, let player else { return }
        player.pause()
        playing = false
        holding = true
    }

    func holdRelease() {
        guard holding, let player else { return }
        player.play()
        playing = true
        holding = false
    }

    func scrub(to fraction: Double) {
        guard let player, let duration = player.currentItem?.duration,
              duration.isNumeric else { return }
        let f = min(1, max(0, fraction))
        progress = f
        player.seek(to: CMTime(seconds: duration.seconds * f, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

/// Inline looping playback with zero system chrome.
struct LoopingPlayerView: UIViewRepresentable {
    let url: URL
    let playback: ReelPlayback

    func makeUIView(context: Context) -> PlayerContainerView {
        PlayerContainerView(url: url, playback: playback)
    }

    func updateUIView(_ view: PlayerContainerView, context: Context) {}

    static func dismantleUIView(_ view: PlayerContainerView, coordinator: ()) {
        view.stop()
    }

    final class PlayerContainerView: UIView {
        private let player: AVPlayer
        // Closure observers RETAIN the player until removed — keep the
        // tokens and tear both down explicitly.
        private var timeToken: Any?
        private var endToken: NSObjectProtocol?

        init(url: URL, playback: ReelPlayback) {
            let item = AVPlayerItem(url: url)
            player = AVPlayer(playerItem: item)
            super.init(frame: .zero)
            playerLayer.player = player
            playerLayer.videoGravity = .resizeAspect
            playback.player = player

            timeToken = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
                queue: .main) { [weak player] time in
                guard let duration = player?.currentItem?.duration,
                      duration.isNumeric, duration.seconds > 0 else { return }
                Task { @MainActor in
                    guard !playback.scrubbing else { return }
                    playback.progress = time.seconds / duration.seconds
                }
            }
            endToken = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: item,
                queue: .main) { [weak player] _ in
                player?.seek(to: .zero)
                player?.play()
            }
            player.play()
            playback.playing = true
        }

        required init?(coder: NSCoder) { fatalError() }

        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

        func stop() {
            player.pause()
            if let timeToken { player.removeTimeObserver(timeToken) }
            timeToken = nil
            if let endToken { NotificationCenter.default.removeObserver(endToken) }
            endToken = nil
        }
    }
}

/// A movie scene as a strip of cinema film: dark base, sprocket holes
/// punched clean through both rails (the room shows through them), edge
/// print down the margin, and the perforations ratchet past while the
/// scene plays. Tap the frame to pause; drag the amber scrub line to walk
/// the reel by hand.
struct FilmStripCard: View {
    let url: URL
    let stock: FilmStock
    let poster: UIImage?
    let isTop: Bool
    let width: CGFloat

    @StateObject private var playback = ReelPlayback()
    @State private var showScrubber = false
    @State private var hideGeneration = 0

    private var railWidth: CGFloat { 27 }
    private var gateWidth: CGFloat { width - railWidth * 2 - 26 }
    private var gateHeight: CGFloat {
        guard let poster, poster.size.width > 0 else { return gateWidth * 9 / 16 }
        // The gate takes the scene's own shape — portrait reels stand tall.
        return min(gateWidth * poster.size.height / poster.size.width, 400)
    }

    var body: some View {
        ZStack {
            filmBase
            gate
            if isTop, showScrubber {
                VStack {
                    Spacer()
                    ReelScrubber(playback: playback)
                        .frame(width: gateWidth - 16, height: 24)
                        .padding(.bottom, 8)
                }
                .transition(.opacity)
            }
        }
        // The strip is cut to the scene — no blank film above or below.
        .frame(width: width, height: gateHeight)
        .compositingGroup()
        .shadow(color: .black.opacity(0.45), radius: 9, y: 6)
        .onChange(of: playback.scrubbing) { _, scrubbing in
            // A hand on the scrub head keeps it out; letting go restarts
            // the clock.
            if scrubbing { hideGeneration += 1 } else if showScrubber { scheduleHide() }
        }
    }

    /// The scrub bar excuses itself after a couple of idle seconds.
    private func scheduleHide() {
        hideGeneration += 1
        let generation = hideGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            guard generation == hideGeneration, !playback.scrubbing else { return }
            withAnimation(.easeInOut(duration: 0.25)) { showScrubber = false }
        }
    }

    private var filmBase: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(red: 0.085, green: 0.08, blue: 0.078))
            HStack {
                SprocketRail(animating: isTop && playback.playing)
                    .frame(width: railWidth)
                Spacer()
                SprocketRail(animating: isTop && playback.playing)
                    .frame(width: railWidth)
            }
            // Edge print, the way the lab burns it into the margin
            Text("REVELA  ·  \(stock.name.uppercased())  ·  SAFETY FILM")
                .accessibilityIdentifier("stack.filmStrip.edge")
                .font(Theme.edge(6.5))
                .kerning(1.5)
                .foregroundStyle(Theme.amber.opacity(0.55))
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 10)
                .offset(x: width / 2 - railWidth - 7)
        }
        .compositingGroup()
    }

    private var gate: some View {
        ZStack {
            Color.black
            if isTop {
                LoopingPlayerView(url: url, playback: playback)
            } else if let poster {
                Image(uiImage: poster).resizable().scaledToFit()
            } else {
                ProgressView().tint(Theme.amber)
            }
        }
        .frame(width: gateWidth, height: gateHeight)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .contentShape(Rectangle())
        .onTapGesture {
            guard isTop else { return }
            withAnimation(.easeInOut(duration: 0.2)) { showScrubber.toggle() }
            if showScrubber { scheduleHide() }
            Haptics.soft()
        }
        .onLongPressGesture(minimumDuration: 0.3) {
            // Held: the film parks in the gate, sprockets and all…
            guard isTop else { return }
            playback.holdPause()
            Haptics.detent()
        } onPressingChanged: { pressing in
            // …and rolls again the moment the finger lifts.
            if !pressing { playback.holdRelease() }
        }
    }
}

/// One perforated rail. The holes are punched OUT of the strip — whatever
/// is behind the card shows through — and crawl downward while the scene
/// runs, film feeding through the gate.
struct SprocketRail: View {
    let animating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animating)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let pitch: CGFloat = 21
            let phase = animating
                ? CGFloat(t.truncatingRemainder(dividingBy: 0.55)) / 0.55 : 0
            Canvas { ctx, size in
                let holeW: CGFloat = 12, holeH: CGFloat = 8.5
                var y = -pitch + phase * pitch
                while y < size.height + pitch {
                    let rect = CGRect(x: (size.width - holeW) / 2, y: y,
                                      width: holeW, height: holeH)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2.5),
                             with: .color(.black))
                    y += pitch
                }
            }
            .blendMode(.destinationOut)
        }
    }
}

/// A thin amber line under the gate: the reel's position, draggable.
struct ReelScrubber: View {
    @ObservedObject var playback: ReelPlayback

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(white: 0.28))
                    .frame(height: 3)
                Capsule().fill(Theme.amber)
                    .frame(width: max(4, geo.size.width * playback.progress), height: 3)
                Circle().fill(Theme.amber)
                    .frame(width: playback.scrubbing ? 13 : 9,
                           height: playback.scrubbing ? 13 : 9)
                    .offset(x: geo.size.width * playback.progress - 5)
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 10)
            .background(.black.opacity(0.32), in: Capsule())
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        playback.scrubbing = true
                        playback.scrub(to: (value.location.x - 10) / (geo.size.width - 20))
                    }
                    .onEnded { _ in playback.scrubbing = false }
            )
        }
    }
}

// MARK: - Picking a print up off the fridge or a frame

@MainActor
final class PickupRouter: ObservableObject {
    static let shared = PickupRouter()
    @Published var selection: MagnetSelection?
    private init() {}
}

/// The room softly blurs and the print zooms into your hand. Pinch to look
/// closer, pan while zoomed, pinch back out to arm's length — and drag the
/// print to flick it back into the scene, the blur lifting as it goes.
struct PrintPickupOverlay: View {
    @EnvironmentObject private var store: RollStore
    @ObservedObject private var router = PickupRouter.shared
    let selection: MagnetSelection

    @State private var held = false
    @State private var dragOffset: CGSize = .zero
    @State private var showShare = false
    @State private var confirmDelete = false

    @State private var zoomScale: CGFloat = 1
    @State private var lastZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero

    private var dragDistance: CGFloat {
        hypot(dragOffset.width, dragOffset.height)
    }
    private var dragProgress: CGFloat {
        min(1, dragDistance / 380)
    }

    var body: some View {
        ZStack {
            // The room out of focus — sharpening again as the print travels
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
                .opacity(held ? Double(1 - dragProgress) : 0)
                .onTapGesture { putDown() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Put it down")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("pickup.putDown")

            content
                .scaleEffect((held ? 1 : 0.22)
                             * (1 - 0.28 * dragProgress)
                             * zoomScale)
                .offset(x: dragOffset.width + pan.width,
                        y: dragOffset.height + pan.height)
                .opacity(held ? 1 : 0)
                .shadow(color: .black.opacity(0.55), radius: 16, y: 10)
                .gesture(pickupGestures)

            // Share stays up top; the destructive/transform pair sits along
            // the bottom — bin far LEFT, rotate far RIGHT — never neighbors,
            // matching the open-box stack.
            VStack {
                HStack {
                    Spacer()
                    Button {
                        showShare = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.paper)
                            .padding(10)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("Share photo")
                    .accessibilityIdentifier("pickup.share")
                }
                Spacer()
                HStack {
                    Button {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.stopBath.opacity(0.9))
                            .padding(12)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("Delete this photo")
                    .accessibilityIdentifier("pickup.delete")
                    Spacer()
                    Button {
                        SoundEngine.shared.play(.windTick, volume: 0.7)
                        Haptics.detent()
                        store.rotateFrame(rollID: selection.roll.id, frameID: selection.frame.id)
                    } label: {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.silver)
                            .padding(12)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("Rotate this photo")
                    .accessibilityIdentifier("pickup.rotate")
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 40)
            .opacity(held ? Double(1 - dragProgress) : 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pickup.root")
        .onAppear {
            SoundEngine.shared.play(.photoFlip, volume: 0.6)
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { held = true }
        }
        .sheet(isPresented: $showShare) {
            ActivityShareSheet(items: [store.developedURL(selection.roll, frame: selection.frame)])
        }
        .confirmationDialog("Delete this photo?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete everywhere", role: .destructive) { deletePhoto(alsoLibrary: true) }
            Button("Delete from Revela only") { deletePhoto(alsoLibrary: false) }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("“Delete everywhere” also removes it from your Photos library.")
        }
    }

    private func deletePhoto(alsoLibrary: Bool) {
        SoundEngine.shared.play(.bookThump, volume: 0.5)
        Haptics.detent()
        store.deleteFrame(rollID: selection.roll.id, frameID: selection.frame.id,
                          alsoLibrary: alsoLibrary)
        withAnimation(.easeOut(duration: 0.3)) { held = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.3)) {
            router.selection = nil
        }
    }

    @ViewBuilder
    private var content: some View {
        if selection.framed {
            FramedPickupView(roll: selection.roll, frame: selection.frame)
        } else {
            PrintView(roll: selection.roll, frame: selection.frame, isTop: true)
        }
    }

    private var pickupGestures: some Gesture {
        let magnify = MagnificationGesture()
            .onChanged { value in
                zoomScale = min(5, max(0.85, lastZoom * value))
            }
            .onEnded { _ in
                if zoomScale < 1.08 {
                    withAnimation(.spring(duration: 0.3)) { zoomScale = 1; pan = .zero }
                    lastZoom = 1; lastPan = .zero
                } else {
                    lastZoom = zoomScale
                }
            }

        let drag = DragGesture(coordinateSpace: .global)
            .onChanged { value in
                if zoomScale > 1.02 {
                    pan = CGSize(width: lastPan.width + value.translation.width,
                                 height: lastPan.height + value.translation.height)
                } else {
                    dragOffset = value.translation
                }
            }
            .onEnded { value in
                if zoomScale > 1.02 {
                    lastPan = pan
                } else if dragDistance > 150 || hypot(value.predictedEndTranslation.width,
                                                      value.predictedEndTranslation.height) > 420 {
                    flickAway(velocity: value.predictedEndTranslation)
                } else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.45)) {
                        dragOffset = .zero
                    }
                }
            }

        return magnify.simultaneously(with: drag)
    }

    /// Flicked back into the scene: it shrinks along the throw as the room
    /// sharpens, then it's gone.
    private func flickAway(velocity: CGSize) {
        SoundEngine.shared.play(.photoFlip, volume: 0.45)
        Haptics.advance()
        withAnimation(.easeIn(duration: 0.22)) {
            dragOffset = CGSize(width: dragOffset.width + velocity.width * 0.6,
                                height: dragOffset.height + velocity.height * 0.6)
            held = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.24)) {
            router.selection = nil
        }
    }

    private func putDown() {
        SoundEngine.shared.play(.photoFlip, volume: 0.35)
        withAnimation(.spring(duration: 0.3)) { held = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.28)) {
            router.selection = nil
        }
    }
}

/// A photo that lives in a frame arrives IN its frame.
struct FramedPickupView: View {
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    @State private var image: UIImage?
    @State private var isPortrait = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [Color(red: 0.48, green: 0.36, blue: 0.22),
                                              Color(red: 0.32, green: 0.23, blue: 0.14)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            ZStack {
                Color(white: 0.15)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ProgressView().tint(Theme.amber)
                }
            }
            .padding(16)
            .clipped()
        }
        .frame(width: isPortrait ? 250 : 330,
               height: isPortrait ? 330 : 250)
        .task(id: store.frameTick[frame.id] ?? 0) {
            let url = store.frameURL(roll, index: frame.index)
            let scale = displayScale
            let loaded = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 900, displayScale: scale)
            }.value
            if let loaded {
                image = loaded
                isPortrait = loaded.size.height > loaded.size.width
            }
        }
    }
}

/// The system share sheet, fed the actual file so the photo itself travels.
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}


/// The shoebox that swallows the stack on the way out.
struct BoxUpBox: View {
    let lidOn: Bool

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(red: 0.78, green: 0.72, blue: 0.59))
                .frame(width: 150, height: 84)
                .offset(y: 26)
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.87, green: 0.81, blue: 0.68),
                                              Color(red: 0.74, green: 0.68, blue: 0.55)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 160, height: 30)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                .offset(y: lidOn ? 18 : -66)
                .opacity(lidOn ? 1 : 0)
        }
        .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
    }
}
