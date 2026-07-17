/// AVFoundation's writer callbacks predate Sendable; each runs on its own
/// serial queue, which is the actual synchronization — the box just says so.
private final class SendableBox<T>: @unchecked Sendable {
    var value: T
    init(_ value: T) { self.value = value }
}

import Foundation
import AVFoundation
import CoreImage

/// Develops a motion scene: every frame goes through the same stock pipeline
/// as a still (with the grain field re-jittered per frame, the way real grain
/// dances), and the soundtrack either stays silent — home movies never talked
/// — or comes back with a warm vinyl character.
enum VideoDeveloper {
    enum DevelopError: Error {
        case unreadable, unwritable, failed
    }

    static func develop(input: URL, output: URL, stock: FilmStock, audio: AudioMode,
                        identityJSON: String? = nil) async throws {
        let asset = AVURLAsset(url: input)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw DevelopError.unreadable
        }
        let audioTrack = audio == .vinyl
            ? try await asset.loadTracks(withMediaType: .audio).first : nil

        let naturalSize = try await videoTrack.load(.naturalSize)
        let transform = try await videoTrack.load(.preferredTransform)
        let frameRate = try await videoTrack.load(.nominalFrameRate)

        // Develop into a sidecar and move into place only on success: a
        // crash mid-write must never leave an unfinalized torso at the
        // output path, where it would read as "already developed."
        let staging = output.deletingLastPathComponent()
            .appendingPathComponent(".developing-" + output.lastPathComponent)
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.removeItem(at: staging)

        let reader = try AVAssetReader(asset: asset)
        let videoOut = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        videoOut.alwaysCopiesSampleData = false
        reader.add(videoOut)

        var audioOut: AVAssetReaderTrackOutput?
        if let audioTrack {
            let out = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false,
            ])
            out.alwaysCopiesSampleData = true
            reader.add(out)
            audioOut = out
        }

        let writer = try AVAssetWriter(outputURL: staging, fileType: .mov)
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: naturalSize.width,
            AVVideoHeightKey: naturalSize.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 30_000_000,
                AVVideoExpectedSourceFrameRateKey: max(18, Int(frameRate.rounded())),
            ],
        ])
        videoIn.expectsMediaDataInRealTime = false
        videoIn.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoIn,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: naturalSize.width,
                kCVPixelBufferHeightKey as String: naturalSize.height,
            ])
        writer.add(videoIn)

        var audioIn: AVAssetWriterInput?
        if audioOut != nil {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 160_000,
            ])
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audioIn = input
        }

        if let identityJSON {
            writer.metadata = PhotoArchive.movieMetadata(identityJSON: identityJSON)
        }

        guard reader.startReading(), writer.startWriting() else {
            throw DevelopError.unwritable
        }
        writer.startSession(atSourceTime: .zero)

        let context = CIContext(options: [.cacheIntermediates: false])
        let vinylBox = SendableBox(VinylState())
        let videoInBox = SendableBox(videoIn)
        let videoOutBox = SendableBox(videoOut)
        let adaptorBox = SendableBox(adaptor)
        let writerBox = SendableBox(writer)
        let readerBox = SendableBox(reader)

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let group = DispatchGroup()

            group.enter()
            let videoQueue = DispatchQueue(label: "revela.videodev.video")
            videoInBox.value.requestMediaDataWhenReady(on: videoQueue) {
                let videoIn = videoInBox.value
                let videoOut = videoOutBox.value
                let adaptor = adaptorBox.value
                while videoIn.isReadyForMoreMediaData {
                    // Each frame's CI graph and buffers must die with the
                    // iteration — 700+ frames of accumulated autoreleased
                    // pixel data is a jetsam, not a develop.
                    let finished = autoreleasepool { () -> Bool in
                        guard let sample = videoOut.copyNextSampleBuffer() else {
                            videoIn.markAsFinished()
                            return true
                        }
                        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return false }
                        let pts = CMSampleBufferGetPresentationTimeStamp(sample)

                        var image = CIImage(cvPixelBuffer: pixels)
                        // Grain must dance: jitter the noise field every frame.
                        let jitter = CGPoint(x: .random(in: 0...2048), y: .random(in: 0...2048))
                        image = FilmRenderer.shared.apply(stock: stock, to: image, grainOffset: jitter)

                        guard let pool = adaptor.pixelBufferPool else { return false }
                        var outBuffer: CVPixelBuffer?
                        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &outBuffer)
                        guard let outBuffer else { return false }
                        context.render(image, to: outBuffer)
                        adaptor.append(outBuffer, withPresentationTime: pts)
                        return false
                    }
                    if finished {
                        group.leave()
                        return
                    }
                }
            }

            if let audioOut, let audioIn {
                let audioInBox = SendableBox(audioIn)
                let audioOutBox = SendableBox(audioOut)
                group.enter()
                let audioQueue = DispatchQueue(label: "revela.videodev.audio")
                audioIn.requestMediaDataWhenReady(on: audioQueue) {
                    let audioIn = audioInBox.value
                    let audioOut = audioOutBox.value
                    while audioIn.isReadyForMoreMediaData {
                        let finished = autoreleasepool { () -> Bool in
                            guard let sample = audioOut.copyNextSampleBuffer() else {
                                audioIn.markAsFinished()
                                return true
                            }
                            vinylBox.value.process(sample)
                            audioIn.append(sample)
                            return false
                        }
                        if finished {
                            group.leave()
                            return
                        }
                    }
                }
            }

            group.notify(queue: .global()) {
                let reader = readerBox.value
                let writer = writerBox.value
                if reader.status == .failed {
                    writer.cancelWriting()
                    try? FileManager.default.removeItem(at: staging)
                    cont.resume(throwing: reader.error ?? DevelopError.failed)
                    return
                }
                writer.finishWriting {
                    if writerBox.value.status == .completed {
                        do {
                            try FileManager.default.moveItem(at: staging, to: output)
                            cont.resume()
                        } catch {
                            cont.resume(throwing: error)
                        }
                    } else {
                        try? FileManager.default.removeItem(at: staging)
                        cont.resume(throwing: writerBox.value.error ?? DevelopError.failed)
                    }
                }
            }
        }
    }
}

/// Warm record-player treatment: rolled-off highs, gentle saturation, a bed
/// of hiss, and the occasional dust tick. Stateful across buffers.
private struct VinylState {
    var lowpass: [Float] = [0, 0]      // per-channel one-pole state
    var tickEnergy: Float = 0
    var rng = SystemRandomNumberGenerator()

    mutating func process(_ sample: CMSampleBuffer) {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        var length = 0
        var pointer: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil,
                                          totalLengthOut: &length,
                                          dataPointerOut: &pointer) == kCMBlockBufferNoErr,
              let pointer else { return }

        let floats = UnsafeMutableRawPointer(pointer).bindMemory(
            to: Float.self, capacity: length / MemoryLayout<Float>.size)
        let count = length / MemoryLayout<Float>.size
        let channels = 2
        let alpha: Float = 0.28    // ~3.4 kHz rolloff at 44.1k

        var i = 0
        while i < count {
            for c in 0..<channels where i + c < count {
                var x = floats[i + c]
                lowpass[c] += alpha * (x - lowpass[c])
                x = lowpass[c]
                x = tanhf(x * 1.6) * 0.75                       // warm saturation
                x += Float.random(in: -1...1, using: &rng) * 0.0035  // hiss bed
                if tickEnergy > 0.001 {
                    x += Float.random(in: -1...1, using: &rng) * tickEnergy
                    tickEnergy *= 0.86
                } else if Float.random(in: 0...1, using: &rng) < 0.00004 {
                    tickEnergy = Float.random(in: 0.08...0.3, using: &rng)  // dust tick
                }
                floats[i + c] = max(-1, min(1, x))
            }
            i += channels
        }
    }
}
