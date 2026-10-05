import XCTest
import Combine
import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers
@testable import Revela

/// Shared fixtures: isolated shelves, synthetic negatives and movies.
/// Nothing here touches the real Documents folder, the standard defaults,
/// the Photos library or the network.
enum Fixtures {

    /// A fresh directory under the test host's tmp, removed by the caller.
    static func tempDirectory(_ name: String = #function) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RevelaTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A private defaults suite, wiped on creation.
    static func defaults() -> (UserDefaults, String) {
        let name = "RevelaTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return (d, name)
    }

    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// A colourful left-to-right hue sweep over a top-to-bottom brightness
    /// ramp — every channel varies, so a monochrome develop is detectable.
    static func gradientImage(width: Int, height: Int) -> CIImage {
        let w = CGFloat(width), h = CGFloat(height)
        let red = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: w, y: 0),
            "inputColor0": CIColor(red: 0.9, green: 0.1, blue: 0.1),
            "inputColor1": CIColor(red: 0.1, green: 0.2, blue: 0.9),
        ])!.outputImage!
        let shade = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 0, y: h),
            "inputColor0": CIColor(red: 0.2, green: 0.2, blue: 0.2),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1),
        ])!.outputImage!
        return red.applyingFilter("CIMultiplyCompositing",
                                  parameters: [kCIInputBackgroundImageKey: shade])
            .cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
    }

    static func heicData(width: Int = 96, height: Int = 64) -> Data {
        CIContext().heifRepresentation(of: gradientImage(width: width, height: height),
                                       format: .RGBA8, colorSpace: sRGB, options: [:])!
    }

    static func jpegData(width: Int = 96, height: Int = 64) -> Data {
        CIContext().jpegRepresentation(of: gradientImage(width: width, height: height),
                                       colorSpace: sRGB, options: [:])!
    }

    /// Pixel size of encoded image data, after its orientation property.
    static func pixelSize(of data: Data) -> CGSize? {
        CIImage(data: data, options: [.applyOrientationProperty: true])?.extent.size
    }

    /// Decoded RGBA8 bytes of an encoded image — for "pixels untouched" checks.
    static func rgba(of data: Data) -> (bytes: [UInt8], width: Int, height: Int)? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: sRGB,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (bytes, w, h)
    }

    /// The EXIF UserComment string inside encoded image data, if any.
    static func userComment(of url: URL) -> String? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return nil }
        return exif[kCGImagePropertyExifUserComment] as? String
    }

    // MARK: - Movies

    /// Writes a small H.264 .mov of `frames` frames at `fps`, optionally with a
    /// stereo 44.1 kHz sine soundtrack for the whole duration.
    static func writeMovie(to url: URL, width: Int = 64, height: Int = 48,
                           frames: Int = 24, fps: Int32 = 24,
                           withVideo: Bool = true,
                           withAudio: Bool = false) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        video.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: video,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ])
        if withVideo { writer.add(video) }

        var audio: AVAssetWriterInput?
        var audioFormat: CMAudioFormatDescription?
        if withAudio {
            var asbd = AudioStreamBasicDescription(
                mSampleRate: 44_100, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
                mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
            CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil,
                                           magicCookieSize: 0, magicCookie: nil,
                                           extensions: nil, formatDescriptionOut: &audioFormat)
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 128_000,
            ])
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audio = input
        }

        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        let ctx = CIContext()
        for i in 0..<(withVideo ? frames : 0) {
            while !video.isReadyForMoreMediaData { await Task.yield() }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
            let level = CGFloat(i) / CGFloat(max(1, frames - 1))
            let img = CIImage(color: CIColor(red: level, green: 0.5, blue: 1 - level))
                .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
            ctx.render(img, to: pb!)
            adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        if withVideo { video.markAsFinished() }

        if let audio, let audioFormat {
            let rate = 44_100
            let total = rate * frames / Int(fps)
            let chunk = 4_096
            var written = 0
            while written < total {
                while !audio.isReadyForMoreMediaData { await Task.yield() }
                let n = min(chunk, total - written)
                var samples = [Float](repeating: 0, count: n * 2)
                for k in 0..<n {
                    let v = 0.4 * sinf(2 * .pi * 440 * Float(written + k) / Float(rate))
                    samples[2 * k] = v; samples[2 * k + 1] = v
                }
                var block: CMBlockBuffer?
                let bytes = n * 8
                CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil,
                                                   blockLength: bytes, blockAllocator: nil,
                                                   customBlockSource: nil, offsetToData: 0,
                                                   dataLength: bytes, flags: 0, blockBufferOut: &block)
                samples.withUnsafeBytes {
                    _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!,
                                                      offsetIntoDestination: 0, dataLength: bytes)
                }
                var sample: CMSampleBuffer?
                CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                    allocator: nil, dataBuffer: block!, formatDescription: audioFormat,
                    sampleCount: n, presentationTimeStamp: CMTime(value: CMTimeValue(written),
                                                                  timescale: CMTimeScale(rate)),
                    packetDescriptions: nil, sampleBufferOut: &sample)
                audio.append(sample!)
                written += n
            }
            audio.markAsFinished()
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
    }
}

extension XCTestCase {
    /// Waits — without sleeping — until every roll the store is developing
    /// has come back. Driven by the store's own published state.
    @MainActor
    func waitForDevelop(_ store: RollStore, timeout: TimeInterval = 60,
                        file: StaticString = #filePath, line: UInt = #line) async {
        guard !store.developingRollIDs.isEmpty else { return }
        let done = expectation(description: "develop finished")
        done.assertForOverFulfill = false
        let sub = store.$developingRollIDs.dropFirst().sink { ids in
            if ids.isEmpty { done.fulfill() }
        }
        await fulfillment(of: [done], timeout: timeout)
        sub.cancel()
    }
}
