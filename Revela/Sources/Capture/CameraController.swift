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
    @Published var isRunning = false

    private let sessionQueue = DispatchQueue(label: "revela.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var inflight: [Int64: PhotoDelegate] = [:]

    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    func start() {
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
        session.commitConfiguration()
    }

    /// Capture one frame; completion delivers latent bytes — a Bayer DNG when
    /// available, otherwise the processed HEIF.
    func capture(completion: @escaping (Capture?) -> Void) {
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
