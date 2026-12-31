import Foundation
import ImageIO
import UIKit
import AVFoundation

/// Downsampled decoding via ImageIO — never inflate a 48 MP frame into a
/// full bitmap just to fill a thumbnail (that's a jetsam waiting to happen).
enum ImageLoading {
    /// Largest image (width x height) the darkroom will decode. A few KB of
    /// crafted PNG/TIFF can declare billions of pixels; a real phone or
    /// medium-format frame is under ~150 MP.
    static let maxDecodePixels = 200_000_000

    /// Declared pixel count of encoded image data, read from the header
    /// alone (nothing is decoded). Nil when it can't be read.
    static func pixelCount(of data: Data) -> Int? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              w >= 1, h >= 1 else { return nil }
        let pixels = w * h
        return pixels > Double(Int.max / 2) ? Int.max / 2 : Int(pixels)
    }

    /// Whether `data` is an image small enough to decode. Fails closed.
    static func isDecodable(_ data: Data, maxPixels: Int = maxDecodePixels) -> Bool {
        guard let pixels = pixelCount(of: data) else { return false }
        return pixels <= maxPixels
    }

    static func downsampled(url: URL, maxDimension: CGFloat, displayScale: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return nil
        }
        let thumbOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension * displayScale,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }

    /// `downsampled`, away from Swift's own threads and at most two at a time.
    /// Decoding a HEIC waits for helper threads. Swift has one thread per core
    /// and adds none while they wait, so as many decodes as cores (turning a
    /// print reloads it everywhere it hangs) stopped each other for good, and
    /// every other task in the app with them.
    static func load(url: URL, maxDimension: CGFloat, displayScale: CGFloat) async -> UIImage? {
        await withCheckedContinuation { done in
            decoding.addOperation {
                done.resume(returning: downsampled(url: url, maxDimension: maxDimension, displayScale: displayScale))
            }
        }
    }

    private static let decoding: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "print decoding"
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        return queue
    }()

    /// Poster frame for a developed movie scene.
    static func videoPoster(url: URL, maxDimension: CGFloat) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxDimension * 2, height: maxDimension * 2)
        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        guard let cg = try? await generator.image(at: time).image else { return nil }
        return UIImage(cgImage: cg)
    }
}
