import SwiftUI
import AVKit

/// A box of prints on the table. Flick the top print and it slides off and
/// tucks in at the back of the stack; tap it to hold it close and zoom.
struct PhotoStackView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll

    @State private var order: [Frame] = []
    @State private var flipped = 0
    @State private var dragOffset: CGSize = .zero
    @State private var flying: Frame?
    @State private var zoomFrame: Frame?
    @State private var showProjector = false

    var body: some View {
        ZStack {
            // The tabletop: dark green felt
            RadialGradient(colors: [Color(red: 0.13, green: 0.20, blue: 0.15),
                                    Color(red: 0.06, green: 0.10, blue: 0.07)],
                           center: .center, startRadius: 60, endRadius: 500)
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
                            .offset(isTop ? dragOffset : .zero)
                            .rotationEffect(isTop ? .degrees(Double(dragOffset.width) / 26) : .zero)
                            .zIndex(Double(i))
                            .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                            .gesture(isTop ? dragGesture(frame) : nil)
                            .onTapGesture {
                                if isTop, abs(dragOffset.width) < 4 {
                                    Haptics.detent()
                                    zoomFrame = frame
                                }
                            }
                    }
                }
                .frame(maxHeight: .infinity)

                Text("flick the top print · tap to look closer")
                    .font(Theme.edge(11))
                    .foregroundStyle(Theme.silver.opacity(0.55))
                    .padding(.bottom, 22)
            }
        }
        .onAppear {
            order = roll.frames
            SoundEngine.shared.play(.boxOpen)
        }
        .fullScreenCover(item: $zoomFrame) { frame in
            PhotoZoomView(roll: roll, frame: frame)
        }
        .fullScreenCover(isPresented: $showProjector) {
            ProjectorView(roll: roll)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
    }

    private var header: some View {
        HStack {
            Button {
                SoundEngine.shared.play(.fridgeClose, volume: 0.5)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.silver)
                    .padding(10)
                    .background(.black.opacity(0.35), in: Circle())
            }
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
        .padding(.top, 18)
    }

    private func jitter(_ frame: Frame) -> Double {
        let h = abs(frame.id.hashValue % 100)
        return (Double(h) / 100.0 - 0.5) * 5.0
    }

    private func dragGesture(_ frame: Frame) -> some Gesture {
        DragGesture(coordinateSpace: .global)
            .onChanged { value in
                dragOffset = value.translation
            }
            .onEnded { value in
                if abs(value.translation.width) > 110 || abs(value.predictedEndTranslation.width) > 260 {
                    sendToBack(frame, direction: value.translation.width >= 0 ? 1 : -1)
                } else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.4)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private func sendToBack(_ frame: Frame, direction: CGFloat) {
        SoundEngine.shared.play(.photoFlip)
        Haptics.advance()
        // Fly out…
        withAnimation(.easeIn(duration: 0.16)) {
            dragOffset = CGSize(width: direction * 560, height: dragOffset.height * 1.4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            // …and land at the bottom of the stack.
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
        VStack(spacing: 0) {
            ZStack {
                Rectangle().fill(Color(white: 0.12))
                if let image {
                    if isPortrait {
                        // Portrait shot on landscape paper: lying on its side.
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
            .overlay {
                if frame.isVideo {
                    // A movie scene in the box: sprocket edges + play badge
                    VStack {
                        SprocketStrip()
                        Spacer()
                        SprocketStrip()
                    }
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.6), radius: 4)
                }
            }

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
        .rotationEffect(.degrees(isPortrait && isTop ? 90 : 0))
        .animation(.spring(duration: 0.45, bounce: 0.2), value: isTop)
        .task {
            guard image == nil else { return }
            let url = store.developedURL(roll, frame: frame)
            let isVideo = frame.isVideo
            let loaded = await Task.detached {
                isVideo ? ImageLoading.videoPoster(url: url, maxDimension: 700)
                        : ImageLoading.downsampled(url: url, maxDimension: 700)
            }.value
            if let loaded {
                image = loaded
                isPortrait = loaded.size.height > loaded.size.width
            }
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

/// Holding a print up close: pinch to zoom, drag to pan, double-tap to flip
/// between fit and close.
struct PhotoZoomView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll
    let frame: Frame

    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if frame.isVideo {
                if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea()
                }
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(zoomAndPan)
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(duration: 0.35)) {
                            if scale > 1.05 {
                                scale = 1; offset = .zero
                            } else {
                                scale = 2.6
                            }
                            lastScale = scale
                            lastOffset = offset
                        }
                    }
            } else {
                ProgressView().tint(Theme.amber)
            }

            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.silver)
                            .padding(10)
                            .background(.black.opacity(0.4), in: Circle())
                    }
                    Spacer()
                    ShareLink(item: store.developedURL(roll, frame: frame),
                              preview: SharePreview("\(roll.stock.name) · frame \(frame.index)")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.silver)
                            .padding(10)
                            .background(.black.opacity(0.4), in: Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                Spacer()
            }
        }
        .task {
            if frame.isVideo {
                let p = AVPlayer(url: store.videoURL(roll, index: frame.index))
                p.play()
                player = p
            } else {
                let url = store.frameURL(roll, index: frame.index)
                image = await Task.detached {
                    ImageLoading.downsampled(url: url, maxDimension: 1600)
                }.value
            }
        }
        .onDisappear { player?.pause() }
        .statusBarHidden()
    }

    private var zoomAndPan: some Gesture {
        SimultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    scale = min(6, max(1, lastScale * value))
                }
                .onEnded { _ in
                    lastScale = scale
                    if scale <= 1.02 {
                        withAnimation(.spring(duration: 0.3)) { offset = .zero }
                        lastOffset = .zero
                    }
                },
            DragGesture()
                .onChanged { value in
                    guard scale > 1.02 else { return }
                    offset = CGSize(width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height)
                }
                .onEnded { _ in
                    lastOffset = offset
                }
        )
    }
}


/// One print held over the felt — the bordered lab print first, the raw
/// close-up only if you lean in. Used when a photo is plucked off the
/// fridge or a shelf frame.
struct SinglePrintView: View {
    @Environment(\.dismiss) private var dismiss
    let roll: Roll
    let frame: Frame

    @State private var zooming = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.13, green: 0.20, blue: 0.15),
                                    Color(red: 0.06, green: 0.10, blue: 0.07)],
                           center: .center, startRadius: 60, endRadius: 500)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        SoundEngine.shared.play(.photoFlip, volume: 0.4)
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.silver)
                            .padding(10)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    Spacer()
                    ShareLink(item: frame.isVideo
                              ? URL(fileURLWithPath: "") : shareURL,
                              preview: SharePreview("\(roll.stock.name) · frame \(frame.index)")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.silver)
                            .padding(10)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                Spacer()
                PrintView(roll: roll, frame: frame, isTop: true)
                    .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
                    .onTapGesture {
                        Haptics.detent()
                        zooming = true
                    }
                Spacer()

                Text("tap the print to look closer")
                    .font(Theme.edge(11))
                    .foregroundStyle(Theme.silver.opacity(0.55))
                    .padding(.bottom, 22)
            }
        }
        .onAppear { SoundEngine.shared.play(.photoFlip, volume: 0.6) }
        .fullScreenCover(isPresented: $zooming) {
            PhotoZoomView(roll: roll, frame: frame)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
    }

    private var shareURL: URL {
        // Environment isn't available in computed props for the store, so
        // rebuild the path the same way RollStore does.
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(
            "rolls/\(roll.id.uuidString)/frame-\(String(format: "%02d", frame.index)).heic")
    }
}
