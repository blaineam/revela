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
                .position(x: geo.size.width - 40, y: geo.size.height - 54)
            }
        }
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
            Spacer()
            VStack(spacing: 2) {
                Text(roll.stock.name.uppercased())
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.amber)
                Text("\(min(flipped % max(order.count, 1) + 1, order.count)) / \(order.count)")
                    .font(Theme.edge(11))
                    .foregroundStyle(Theme.silver)
                    .contentTransition(.numericText())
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
        }
        .padding(.horizontal, 20)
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) { lidOn = true }
            SoundEngine.shared.play(.fridgeClose, volume: 0.55)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { close() }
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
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
                // A movie scene: a clean white card, like a little projection
                // screen — the scene plays inline, no chrome, no caption.
                ZStack {
                    Color.white
                    if isTop {
                        LoopingPlayerView(url: store.videoURL(roll, index: frame.index))
                    } else if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        ProgressView().tint(Theme.amber)
                    }
                }
                .frame(width: imageWidth, height: imageHeight)
                .clipped()
                .padding(14)
                .background(Color.white)
                .frame(width: paperWidth)
            } else {
                stillCard
            }
        }
        .rotationEffect(.degrees(isPortrait && isTop ? 90 : 0))
        .animation(.spring(duration: 0.45, bounce: 0.2), value: isTop)
        .task(id: store.frameTick[frame.id] ?? 0) {
            let url = store.developedURL(roll, frame: frame)
            let isVideo = frame.isVideo
            let loaded = await Task.detached {
                isVideo ? await ImageLoading.videoPoster(url: url, maxDimension: 700)
                        : ImageLoading.downsampled(url: url, maxDimension: 700)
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

/// Inline looping playback with zero system chrome.
/// (AVPlayerLooper demands an EMPTY AVQueuePlayer at init — pre-seeding it
/// is a SIGABRT.)
struct LoopingPlayerView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerContainerView {
        PlayerContainerView(url: url)
    }

    func updateUIView(_ view: PlayerContainerView, context: Context) {}

    static func dismantleUIView(_ view: PlayerContainerView, coordinator: ()) {
        view.stop()
    }

    final class PlayerContainerView: UIView {
        private let player: AVQueuePlayer
        private var looper: AVPlayerLooper?

        init(url: URL) {
            player = AVQueuePlayer()
            super.init(frame: .zero)
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            playerLayer.player = player
            playerLayer.videoGravity = .resizeAspect
            player.play()
        }

        required init?(coder: NSCoder) { fatalError() }

        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

        func stop() {
            player.pause()
            looper = nil
        }
    }
}

/// The perforated edge of a strip of movie film.
struct SprocketStrip: View {
    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<14, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.black.opacity(0.75))
                    .frame(width: 8, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
        .background(.black.opacity(0.35))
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

            content
                .scaleEffect((held ? 1 : 0.22)
                             * (1 - 0.28 * dragProgress)
                             * zoomScale)
                .offset(x: dragOffset.width + pan.width,
                        y: dragOffset.height + pan.height)
                .opacity(held ? 1 : 0)
                .shadow(color: .black.opacity(0.55), radius: 16, y: 10)
                .gesture(pickupGestures)

            // Rotate + share, out of the way in the corner
            VStack {
                HStack {
                    Spacer()
                    Button {
                        SoundEngine.shared.play(.windTick, volume: 0.7)
                        Haptics.detent()
                        store.rotateFrame(rollID: selection.roll.id, frameID: selection.frame.id)
                    } label: {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.paper)
                            .padding(10)
                            .background(.black.opacity(0.45), in: Circle())
                    }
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
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .opacity(held ? Double(1 - dragProgress) : 0)
        }
        .onAppear {
            SoundEngine.shared.play(.photoFlip, volume: 0.6)
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { held = true }
        }
        .sheet(isPresented: $showShare) {
            ActivityShareSheet(items: [store.developedURL(selection.roll, frame: selection.frame)])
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            router.selection = nil
        }
    }

    private func putDown() {
        SoundEngine.shared.play(.photoFlip, volume: 0.35)
        withAnimation(.spring(duration: 0.3)) { held = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            router.selection = nil
        }
    }
}

/// A photo that lives in a frame arrives IN its frame.
struct FramedPickupView: View {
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
            let loaded = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 900)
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
