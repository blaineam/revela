import Foundation
import AVFoundation
import UIKit

/// Owns the capture session. Captures at the sensor's maximum photo
/// dimensions with quality prioritized — the pipeline deserves every pixel.
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var isAuthorized = false
    @Published var isRunning = false

    private let sessionQueue = DispatchQueue(label: "revela.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var inflight: [Int64: PhotoDelegate] = [:]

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
            if let biggest = camera.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = biggest
            }
        }
        session.commitConfiguration()
    }

    /// Capture one frame; completion delivers sensor-fresh HEIF bytes.
    func capture(completion: @escaping (Data?) -> Void) {
        sessionQueue.async { [self] in
            let settings: AVCapturePhotoSettings
            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }
            settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
            settings.photoQualityPrioritization = .quality

            let delegate = PhotoDelegate { [weak self] data in
                DispatchQueue.main.async { completion(data) }
                self?.sessionQueue.async {
                    self?.inflight[settings.uniqueID] = nil
                }
            }
            inflight[settings.uniqueID] = delegate
            photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    /// Tap to focus/expose, in layer coordinates converted by the caller.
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
    private let completion: (Data?) -> Void

    init(completion: @escaping (Data?) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        completion(error == nil ? photo.fileDataRepresentation() : nil)
    }
}
