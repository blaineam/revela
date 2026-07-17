import SwiftUI
import AVKit

/// Projector Night: the roll on the big screen. Mirror to a TV via AirPlay
/// and the whole room gets the carousel — fan hum, lamp glow, ka-chunk.
/// Tap the right side to advance, left to go back; the reel keeps its own
/// pace if you let it.
struct ProjectorView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let roll: Roll

    @State private var index = 0
    @State private var lampDip = false
    @State private var autoAdvance = true
    @State private var timer: Timer?
    @State private var image: UIImage?
    @State private var player: AVPlayer?

    private var frames: [Frame] { roll.frames }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // The beam
            RadialGradient(colors: [Color(red: 1, green: 0.93, blue: 0.78).opacity(0.10), .clear],
                           center: .center, startRadius: 40, endRadius: 500)
                .ignoresSafeArea()

            // The slide, in its mount
            VStack {
                Spacer()
                slide
                    .opacity(lampDip ? 0 : 1)
                Spacer()

                controls
            }
        }
        .statusBarHidden()
        .onAppear {
            SoundEngine.shared.startLoop(.fanHum, volume: 0.5)
            show(index: 0, chunk: false)
            scheduleAuto()
        }
        .onDisappear {
            SoundEngine.shared.stopLoop(.fanHum)
            timer?.invalidate()
            player?.pause()
            ProjectionState.shared.clear()
        }
        .contentShape(Rectangle())
        .onTapGesture { location in
            if location.x > UIScreen.main.bounds.width / 2 {
                advance(1)
            } else {
                advance(-1)
            }
        }
    }

    private var slide: some View {
        // Cardboard slide mount; the image lives strictly INSIDE its window
        // (portrait frames letterbox, like real mounted slides).
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(red: 0.93, green: 0.91, blue: 0.86))
            .aspectRatio(1.35, contentMode: .fit)
            .overlay {
                GeometryReader { win in
                    Group {
                        if let frame = frames[safe: index], frame.isVideo {
                            if let player {
                                PlayerLayerView(player: player, gravity: .resizeAspectFill)
                            }
                        } else if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .frame(width: win.size.width, height: win.size.height)
                    .clipped()
                    .brightness(0.03)
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(26)
            }
            .overlay(alignment: .bottomTrailing) {
                Text("\(roll.stock.name) · \(index + 1)")
                    .font(Theme.edge(9))
                    .foregroundStyle(Color(white: 0.45))
                    .padding(8)
            }
            .padding(.horizontal, 14)
            .shadow(color: Color(red: 1, green: 0.9, blue: 0.7).opacity(0.25), radius: 40)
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
            Spacer()
            Text("\(index + 1) / \(frames.count)")
                .font(Theme.edge(12))
                .foregroundStyle(Theme.silver.opacity(0.7))
                .contentTransition(.numericText())
            Spacer()
            // Put it on the TV
            AirPlayButton()
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.08), in: Circle())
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
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private func advance(_ direction: Int) {
        guard !frames.isEmpty else { return }
        let next = (index + direction + frames.count) % frames.count
        SoundEngine.shared.play(.kachunk)
        Haptics.advance()
        withAnimation(.linear(duration: 0.12)) { lampDip = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            show(index: next, chunk: false)
            withAnimation(.linear(duration: 0.15)) { lampDip = false }
        }
        scheduleAuto()
    }

    private func show(index newIndex: Int, chunk: Bool) {
        index = newIndex
        image = nil
        player?.pause()
        player = nil
        guard let frame = frames[safe: newIndex] else { return }
        if frame.isVideo {
            let p = AVPlayer(url: store.videoURL(roll, index: frame.index))
            p.isMuted = false
            p.play()
            player = p
            ProjectionState.shared.show(image: nil, player: p,
                                        caption: "\(roll.stock.name) · \(newIndex + 1)")
        } else {
            let url = store.frameURL(roll, index: frame.index)
            Task {
                let loaded = await Task.detached {
                    ImageLoading.downsampled(url: url, maxDimension: 2200)
                }.value
                image = loaded
                ProjectionState.shared.show(image: loaded, player: nil,
                                            caption: "\(roll.stock.name) · \(newIndex + 1)")
            }
        }
    }

    private func scheduleAuto() {
        timer?.invalidate()
        guard autoAdvance else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 7, repeats: true) { _ in
            DispatchQueue.main.async {
                // Let a movie scene finish its own show
                if let frame = frames[safe: index], frame.isVideo { return }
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
