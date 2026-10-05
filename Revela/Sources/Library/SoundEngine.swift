import Foundation
import AVFoundation

/// The mechanical voice of the camera. Small pools per sound so rapid
/// ratchet ticks can overlap; ambient session so we never fight the user's
/// music and the mute switch is respected.
final class SoundEngine {
    static let shared = SoundEngine()

    enum Sound: String, CaseIterable {
        case shutter, windTick = "wind_tick", windThrow = "wind_throw"
        case filmLoad = "film_load"
        case rewindShort = "rewind_short", rewindMed = "rewind_med", rewindLong = "rewind_long"
        case fridgeOpen = "fridge_open", fridgeClose = "fridge_close"
        case photoFlip = "photo_flip", envelope, boxOpen = "box_open"
        case fanHum = "fan_hum", kachunk, stamp, mailWhoosh = "mail_whoosh"
        case cineRun = "cine_run", kitchenRadio = "kitchen_radio"
        case clink, jarRattle = "jar_rattle", bookThump = "book_thump"
        case clockTick = "clock_tick", rustle
        case dogPant = "dog_pant", dogJingle = "dog_jingle"
        case bookOpen = "book_open"
        case foilTear = "foil_tear"
        case gears, catMeow = "cat_meow"
        case slosh, windSoft = "wind_soft"
    }

    private var pools: [Sound: [AVAudioPlayer]] = [:]
    private var loopers: [Sound: AVAudioPlayer] = [:]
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

    /// The UI tests run silent.
    private var muted: Bool {
        #if DEBUG
        return UITestMode.isOn
        #else
        return false
        #endif
    }

    func play(_ sound: Sound, volume: Float = 1.0, after delay: TimeInterval = 0) {
        if muted { return }
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            guard let pool = pools[sound] else { return }
            let player = pool.first { !$0.isPlaying } ?? pool.first
            player?.volume = volume
            player?.currentTime = 0
            player?.play()
        }
    }

    /// The rewind crank works as long as there's film on the spool.
    private var rewindPlayer: AVAudioPlayer?

    /// The rewind lasts as long as the roll deserves: the nearest asset is
    /// rate-shifted so twelve frames crank longer than three.
    func playRewind(frames: Int) {
        if muted { return }
        let target = Self.rewindDuration(frames: frames)
        let sound: Sound = frames < 8 ? .rewindShort : frames < 20 ? .rewindMed : .rewindLong
        queue.async { [self] in
            guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { return }
            player.enableRate = true
            let natural = max(0.2, player.duration)
            player.rate = Float(min(2.0, max(0.5, natural / target)))
            player.volume = 0.9
            player.play()
            rewindPlayer = player
        }
    }

    static func rewindDuration(frames: Int) -> TimeInterval {
        min(3.4, 0.6 + Double(frames) * 0.075)
    }

    func startLoop(_ sound: Sound, volume: Float = 1.0) {
        if muted { return }
        queue.async { [self] in
            if loopers[sound] == nil,
               let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"),
               let player = try? AVAudioPlayer(contentsOf: url) {
                player.numberOfLoops = -1
                loopers[sound] = player
            }
            loopers[sound]?.volume = volume
            loopers[sound]?.currentTime = 0
            loopers[sound]?.play()
        }
    }

    /// Background = quiet: no ambient radio or fan burning the session.
    /// Only the loops that were actually PLAYING come back — a radio the
    /// user switched off stays off.
    private var systemPaused: Set<Sound> = []

    func pauseAllLoops() {
        queue.async { [self] in
            for (sound, player) in loopers where player.isPlaying {
                player.pause()
                systemPaused.insert(sound)
            }
        }
    }

    func resumeAllLoops() {
        queue.async { [self] in
            for sound in systemPaused { loopers[sound]?.play() }
            systemPaused.removeAll()
        }
    }

    func stopLoop(_ sound: Sound) {
        queue.async { [self] in
            loopers[sound]?.stop()
            loopers[sound] = nil
            systemPaused.remove(sound)
        }
    }
}
