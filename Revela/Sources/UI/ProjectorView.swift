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
        ZStack {
            // Cardboard slide mount
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 0.93, green: 0.91, blue: 0.86))
                .aspectRatio(1.35, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Text("\(roll.stock.name) · \(index + 1)")
                        .font(Theme.edge(9))
                        .foregroundStyle(Color(white: 0.45))
                        .padding(8)
                }

            Group {
                if let frame = frames[safe: index], frame.isVideo {
                    if let player {
                        VideoPlayer(player: player)
                            .disabled(true)
                    }
                } else if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
            .padding(26)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .brightness(0.03)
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
        } else {
            let url = store.frameURL(roll, index: frame.index)
            Task {
                image = await Task.detached {
                    ImageLoading.downsampled(url: url, maxDimension: 1600)
                }.value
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
