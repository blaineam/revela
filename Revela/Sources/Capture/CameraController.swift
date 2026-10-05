import Foundation
import AVFoundation
import UIKit

/// One capture off the sensor: RAW when the hardware gives it to us, so the
/// film curve — not Apple's ISP — decides what the photo looks like.
struct Capture {
    let data: Data
    let isRaw: Bool
}

/// Owns the capture session. Prefers Bayer RAW at the sensor's maximum
/// dimensions; falls back to max-quality HEIF where RAW is unavailable.
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var isAuthorized = false
    /// Flash for low-light film: off → auto → on, set from the body toggle.
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var isRunning = false

    @Published var isRecording = false
    /// Every finished scene lands here (manual stop OR reel running out).
    var onSceneFinished: ((URL) -> Void)?

    private let sessionQueue = DispatchQueue(label: "revela.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var device: AVCaptureDevice?
    private var inflight: [Int64: PhotoDelegate] = [:]
    private var movieDelegate: MovieDelegate?
    private var hasAudioInput = false

    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    func start() {
        #if DEBUG
        // UI tests: a camera that is simply there — no permission prompt,
        // no sensor. Captures come from the stub below.
        if UITestMode.isOn {
            isAuthorized = true
            isRunning = true
            return
        }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    if granted { self?.configureAndRun() }
                }
            }
        default:
            isAuthorized = false
        }
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    /// Ties the preview layer to the device's rotation coordinator so the
    /// finder stays horizon-true in any interface orientation, and captures
    /// carry the right rotation. Call from the main thread once the preview
    /// layer exists.
    func attachPreview(_ layer: AVCaptureVideoPreviewLayer) {
        sessionQueue.async { [self] in
            guard let device else { return }
            DispatchQueue.main.async { [self] in
                let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
                rotationCoordinator = coordinator
                rotationObservation = coordinator.observe(
                    \.videoRotationAngleForHorizonLevelPreview,
                    options: [.initial, .new]
                ) { coordinator, _ in
                    let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                    DispatchQueue.main.async {
                        if layer.connection?.isVideoRotationAngleSupported(angle) == true {
                            layer.connection?.videoRotationAngle = angle
                        }
                    }
                }
            }
        }
    }

    private var configured = false

    private func configureAndRun() {
        sessionQueue.async { [self] in
            if !configured {
                configure()
                configured = true
            }
            if !session.isRunning {
                session.startRunning()
            }
            DispatchQueue.main.async { self.isRunning = self.session.isRunning }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        device = camera

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
            // ProRAW is the only 48 MP RAW path — plain Bayer RAW is capped
            // at 12 MP by the API. ProRAW DNGs are still linear scene data;
            // our neutral CIRAWFilter render keeps the film curve in charge.
            if photoOutput.isAppleProRAWSupported {
                photoOutput.isAppleProRAWEnabled = true
            }
            if let biggest = camera.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = biggest
            }
        }
        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        session.commitConfiguration()
    }

    // MARK: - Motion scenes

    /// Start recording a scene. Cine runs at 18 fps, everything else at 24 —
    /// movies on film were never 30. Mic input is attached only when the roll
    /// wants sound.
    func startRecording(fps: Int32, withAudio: Bool, maxSeconds: Double = 30) {
        #if DEBUG
        if UITestMode.isOn {
            isRecording = true
            return
        }
        #endif
        sessionQueue.async { [self] in
            guard !movieOutput.isRecording else { return }

            // Movies record at 1080p. Under the photo preset the movie
            // output writes near-photo-resolution video, and a 30 s reel of
            // those frames is a guaranteed jetsam in the develop bath —
            // grain, halation, and bloom hide the difference anyway.
            if session.sessionPreset != .hd1920x1080,
               session.canSetSessionPreset(.hd1920x1080) {
                session.beginConfiguration()
                session.sessionPreset = .hd1920x1080
                session.commitConfiguration()
            }

            if withAudio, !hasAudioInput,
               let mic = AVCaptureDevice.default(for: .audio),
               let input = try? AVCaptureDeviceInput(device: mic) {
                session.beginConfiguration()
                if session.canAddInput(input) {
                    session.addInput(input)
                    hasAudioInput = true
                }
                session.commitConfiguration()
            }

            if let device,
               device.activeFormat.videoSupportedFrameRateRanges.contains(where: {
                   $0.minFrameRate <= Double(fps) && Double(fps) <= $0.maxFrameRate
               }),
               (try? device.lockForConfiguration()) != nil {
                let duration = CMTime(value: 1, timescale: fps)
                device.activeVideoMinFrameDuration = duration
                device.activeVideoMaxFrameDuration = duration
                device.unlockForConfiguration()
            }

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("scene-\(UUID().uuidString).mov")
            if let connection = movieOutput.connection(with: .video),
               let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
            movieOutput.maxRecordedDuration = CMTime(seconds: maxSeconds, preferredTimescale: 600)
            movieOutput.startRecording(to: url, recordingDelegate: makeMovieDelegate())
            DispatchQueue.main.async { self.isRecording = true }
        }
    }

    /// Stop and hand back the scene file. Completion fires on the main queue.
    func stopRecording(completion: @escaping (URL?) -> Void) {
        #if DEBUG
        // UI tests: the scene is a short synthesized clip of a bundled print.
        if UITestMode.isOn {
            DispatchQueue.main.async { [self] in
                guard isRecording else { completion(nil); return }
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("scene-\(UUID().uuidString).mov")
                MainActor.assumeIsolated { ScreenshotStage.synthesizeDemoMovie(to: url) }
                isRecording = false
                completion(url)
                onSceneFinished?(url)
            }
            return
        }
        #endif
        sessionQueue.async { [self] in
            guard movieOutput.isRecording else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            movieDelegate?.completion = completion
            movieOutput.stopRecording()
        }
    }

    private func makeMovieDelegate() -> MovieDelegate {
        let delegate = MovieDelegate { [weak self] url in
            self?.restoreFrameRate()
            DispatchQueue.main.async {
                self?.isRecording = false
                if let url { self?.onSceneFinished?(url) }
            }
        }
        movieDelegate = delegate
        return delegate
    }

    private func restoreFrameRate() {
        sessionQueue.async { [self] in
            if session.sessionPreset != .photo, session.canSetSessionPreset(.photo) {
                session.beginConfiguration()
                session.sessionPreset = .photo
                session.commitConfiguration()
            }
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            device.activeVideoMinFrameDuration = .invalid
            device.activeVideoMaxFrameDuration = .invalid
            device.unlockForConfiguration()
        }
    }

    /// Capture one frame; completion delivers latent bytes — a Bayer DNG when
    /// available, otherwise the processed HEIF.
    func capture(completion: @escaping (Capture?) -> Void) {
        #if DEBUG
        // UI tests: the "exposure" is a bundled demo print.
        if UITestMode.isOn {
            let data = UITestMode.demoJPEG
            DispatchQueue.main.async {
                completion(data.map { Capture(data: $0, isRaw: false) })
            }
            return
        }
        #endif
        sessionQueue.async { [self] in
            let settings: AVCapturePhotoSettings
            let rawTypes = photoOutput.availableRawPhotoPixelFormatTypes
            let proRaw = rawTypes.first { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }
            let bayer = rawTypes.first { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }
            let hevc: [String: Any]? = photoOutput.availablePhotoCodecTypes.contains(.hevc)
                ? [AVVideoCodecKey: AVVideoCodecType.hevc] : nil

            if let proRaw {
                if let hevc {
                    settings = AVCapturePhotoSettings(rawPixelFormatType: proRaw, processedFormat: hevc)
                } else {
                    settings = AVCapturePhotoSettings(rawPixelFormatType: proRaw)
                }
                settings.photoQualityPrioritization = .balanced
            } else if let bayer {
                if let hevc {
                    settings = AVCapturePhotoSettings(rawPixelFormatType: bayer, processedFormat: hevc)
                } else {
                    settings = AVCapturePhotoSettings(rawPixelFormatType: bayer)
                }
                // Bayer RAW supports only .speed prioritization — any other
                // value makes setPhotoQualityPrioritization: throw (verified
                // on device, iOS 26).
                settings.photoQualityPrioritization = .speed
            } else if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                settings.photoQualityPrioritization = .quality
            } else {
                settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .quality
            }
            settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
            // Our mechanical shutter IS the shutter sound — mute the system
            // one wherever regional law allows.
            if photoOutput.isShutterSoundSuppressionSupported {
                settings.isShutterSoundSuppressionEnabled = true
            }

            if let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
               let connection = photoOutput.connection(with: .video),
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }

            let delegate = PhotoDelegate { [weak self] capture in
                DispatchQueue.main.async { completion(capture) }
                self?.sessionQueue.async {
                    self?.inflight[settings.uniqueID] = nil
                }
            }
            inflight[settings.uniqueID] = delegate
            if photoOutput.supportedFlashModes.contains(flashMode) {
                settings.flashMode = flashMode
            }

            photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    /// Tap to focus/expose, in device coordinates converted by the caller.
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = devicePoint
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = devicePoint
                device.exposureMode = .autoExpose
            }
            device.unlockForConfiguration()
        }
    }
}

private final class MovieDelegate: NSObject, AVCaptureFileOutputRecordingDelegate {
    private let onFinish: (URL?) -> Void
    var completion: ((URL?) -> Void)?

    init(onFinish: @escaping (URL?) -> Void) {
        self.onFinish = onFinish
    }

    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        // maxRecordedDuration trips an "error" we should treat as success.
        let ok = error == nil || FileManager.default.fileExists(atPath: outputFileURL.path)
        onFinish(ok ? outputFileURL : nil)
        let completion = completion
        DispatchQueue.main.async { completion?(nil) }
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: (Capture?) -> Void
    private var rawData: Data?
    private var processedData: Data?

    init(completion: @escaping (Capture?) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil else { return }
        if photo.isRawPhoto {
            rawData = photo.fileDataRepresentation()
        } else {
            processedData = photo.fileDataRepresentation()
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        if let rawData {
            completion(Capture(data: rawData, isRaw: true))
        } else if let processedData {
            completion(Capture(data: processedData, isRaw: false))
        } else {
            completion(nil)
        }
    }
}
