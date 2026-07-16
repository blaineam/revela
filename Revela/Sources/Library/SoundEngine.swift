import Foundation
import AVFoundation

/// The mechanical voice of the camera. Small pools per sound so rapid
/// ratchet ticks can overlap; ambient session so we never fight the user's
/// music and the mute switch is respected.
final class SoundEngine {
    static let shared = SoundEngine()

    enum Sound: String, CaseIterable {
        case shutter, windTick = "wind_tick", windThrow = "wind_throw"
        case filmLoad = "film_load", rewind
        case fridgeOpen = "fridge_open", fridgeClose = "fridge_close"
        case photoFlip = "photo_flip", envelope, boxOpen = "box_open"
    }

    private var pools: [Sound: [AVAudioPlayer]] = [:]
    private let queue = DispatchQueue(label: "revela.sound")

    private init() {
        queue.async { [self] in
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            for sound in Sound.allCases {
                guard let url = Bundle.main.url(forResource: sound.rawValue,
                                                withExtension: "wav") else { continue }
                let poolSize = sound == .windTick ? 4 : 2
                var pool: [AVAudioPlayer] = []
                for _ in 0..<poolSize {
                    if let player = try? AVAudioPlayer(contentsOf: url) {
                        player.prepareToPlay()
                        pool.append(player)
                    }
                }
                pools[sound] = pool
            }
        }
    }

    /// Warm the pools early so the first shutter isn't late.
    func prepare() {}

    func play(_ sound: Sound, volume: Float = 1.0) {
        queue.async { [self] in
            guard let pool = pools[sound] else { return }
            let player = pool.first { !$0.isPlaying } ?? pool.first
            player?.volume = volume
            player?.currentTime = 0
            player?.play()
        }
    }
}
