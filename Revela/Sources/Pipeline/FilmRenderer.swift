import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
#if canImport(UIKit)
import UIKit
#endif

/// Develops a latent capture into a finished frame.
///
/// Order matters and mirrors the physical process: color response (the
/// emulsion) → halation (light misbehaving inside the film base) → grain
/// (the developed silver) → optics (the camera around the film).
final class FilmRenderer {
    static let shared = FilmRenderer()

    private let context: CIContext
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    private init() {
        context = CIContext(options: [
            .cacheIntermediates: false,
            .name: "RevelaLab",
        ])
    }

    /// Renders latent capture data through a stock. Returns HEIF data of the
    /// developed frame at full capture resolution.
    ///
    /// RAW latents are the preferred path: the Bayer DNG is demosaiced with a
    /// neutral render — no boost, no sharpening — so the stock's curve, not
    /// Apple's ISP, decides the character of the photo.
    ///
    /// `identityJSON`, when given, is written into the print's EXIF
    /// UserComment by this same encode — the Photos archive's identity costs
    /// no second pass over the file.
    func develop(latent data: Data, isRaw: Bool, stock: FilmStock,
                 identityJSON: String? = nil) -> Data? {
        // Decompression-bomb guard: refuse absurd declared dimensions before
        // any decoder allocates for them (Lab negatives come from outside).
        // (RAW latents come from our own camera; only a *known* oversize
        // dimension refuses them, so an unreadable header can't block a shot.)
        if isRaw {
            if let pixels = ImageLoading.pixelCount(of: data), pixels > ImageLoading.maxDecodePixels { return nil }
        } else {
            guard ImageLoading.isDecodable(data) else { return nil }
        }
        guard var image = decodeLatent(data, isRaw: isRaw) else { return nil }
        image = image.transformed(by: .init(translationX: -image.extent.origin.x,
                                            y: -image.extent.origin.y))
        let developed = PhotoArchive.stamping(apply(stock: stock, to: image),
                                              identityJSON: identityJSON)
        return context.heifRepresentation(
            of: developed,
            format: .RGBA8,
            colorSpace: colorSpace,
            options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.92]
        )
    }

    private func decodeLatent(_ data: Data, isRaw: Bool) -> CIImage? {
        if isRaw, let raw = CIRAWFilter(imageData: data, identifierHint: nil) {
            raw.boostAmount = 0            // no adaptive "look" — flat, honest response
            raw.localToneMapAmount = 0     // no HDR local tone mapping
            if raw.isSharpnessSupported { raw.sharpnessAmount = 0 }
            if var out = raw.outputImage {
                // The zero-boost demosaic is honest but *flat* — the baseline
                // tone response a lab scanner (or the ISP) would add is
                // missing, and every stock recipe was tuned against normal-
                // contrast input. Restore that baseline deterministically —
                // a fixed gentle S-curve plus vibrance, the same for every
                // frame — so the stock's curve starts from a proper scan,
                // not a washed-out one. (Adaptive per-scene boost stays off.)
                out = out.applyingFilter("CIToneCurve", parameters: [
                    "inputPoint0": CIVector(x: 0.00, y: 0.00),
                    "inputPoint1": CIVector(x: 0.25, y: 0.205),
                    "inputPoint2": CIVector(x: 0.50, y: 0.50),
                    "inputPoint3": CIVector(x: 0.75, y: 0.795),
                    "inputPoint4": CIVector(x: 1.00, y: 1.00),
                ])
                out = out.applyingFilter("CIVibrance", parameters: [
                    "inputAmount": 0.22,
                ])
                // Whether CIRAWFilter applies the DNG's EXIF orientation
                // varies by format (ProRAW: yes; some Bayer DNGs: no).
                // Applying it blindly rotated every ProRAW frame 90° — so
                // only orient when the output extent still matches the
                // stored (un-oriented) pixel dimensions.
                if let source = CGImageSourceCreateWithData(data as CFData, nil),
                   let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                   let exif = props[kCGImagePropertyOrientation] as? UInt32,
                   (5...8).contains(exif),
                   let pw = props[kCGImagePropertyPixelWidth] as? Double,
                   let ph = props[kCGImagePropertyPixelHeight] as? Double, pw != ph,
                   abs(out.extent.width - pw) < 2, abs(out.extent.height - ph) < 2 {
                    // Output still has sensor-native dimensions, so the
                    // decoder didn't orient — do it ourselves.
                    out = out.oriented(forExifOrientation: Int32(exif))
                }
                return out
            }
        }
        return CIImage(data: data, options: [.applyOrientationProperty: true])
    }

    /// Full pipeline on a CIImage. Also used for thumbnails and, later, Lab Mode.
    /// `grainOffset` shifts the noise field — pass a fresh offset per video
    /// frame so grain dances instead of freezing in place.
    func apply(stock: FilmStock, to input: CIImage, grainOffset: CGPoint = .zero) -> CIImage {
        var image = input

        // 1. Emulsion: the baked characteristic-curve cube.
        let cube = CIFilter.colorCubeWithColorSpace()
        cube.inputImage = image
        cube.cubeDimension = Float(CubeBuilder.dimension)
        cube.cubeData = CubeBuilder.cubeData(for: stock)
        cube.colorSpace = colorSpace
        image = cube.outputImage ?? image

        // Scale spatial effects relative to a 4032px-wide reference frame.
        let scale = max(image.extent.width, image.extent.height) / 4032.0

        // 2. Halation: bright highlights bleed red through the base.
        if stock.halation > 0.01 {
            image = halation(image, strength: stock.halation, scale: scale)
        }

        // 3. Bloom: highlight diffusion — the "glow" of uncoated-era optics
        // and dense negatives that a clinical digital pipeline never has.
        if stock.bloom > 0.01 {
            let bloom = CIFilter.bloom()
            bloom.inputImage = image
            bloom.intensity = Float(stock.bloom)
            bloom.radius = Float(24 * scale)
            image = (bloom.outputImage ?? image).cropped(to: input.extent)
        }

        // 4. Grain: monochrome plate, soft-light blended.
        if stock.grainAmount > 0.01 {
            image = grain(image, amount: stock.grainAmount, size: stock.grainSize,
                          scale: scale, offset: grainOffset)
        }

        // 5. Optics: vignette.
        if stock.vignette > 0.01 {
            let vig = CIFilter.vignette()
            vig.inputImage = image
            vig.intensity = Float(stock.vignette * 1.4)
            vig.radius = Float(1.6)
            image = (vig.outputImage ?? image).cropped(to: input.extent)
        }

        return image.cropped(to: input.extent)
    }

    func halation(_ image: CIImage, strength: Double, scale: CGFloat) -> CIImage {
        // Isolate energy above the knee, then let it glow red-orange.
        let knee = CIFilter.colorMatrix()
        knee.inputImage = image
        let gain: CGFloat = 3.0
        knee.rVector = CIVector(x: gain, y: 0, z: 0, w: 0)
        knee.gVector = CIVector(x: 0, y: gain, z: 0, w: 0)
        knee.bVector = CIVector(x: 0, y: 0, z: gain, w: 0)
        knee.biasVector = CIVector(x: -gain + 1.15, y: -gain + 1.15, z: -gain + 1.15, w: 0)
        guard var glow = knee.outputImage else { return image }
        glow = glow.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
        ])

        let blur = CIFilter.gaussianBlur()
        blur.inputImage = glow
        blur.radius = Float(28 * scale)
        guard let blurred = blur.outputImage else { return image }

        let tintFilter = CIFilter.colorMatrix()
        tintFilter.inputImage = blurred
        let s = CGFloat(strength)
        tintFilter.rVector = CIVector(x: 0.9 * s, y: 0, z: 0, w: 0)
        tintFilter.gVector = CIVector(x: 0, y: 0.22 * s, z: 0, w: 0)
        tintFilter.bVector = CIVector(x: 0, y: 0, z: 0.08 * s, w: 0)
        guard let tinted = tintFilter.outputImage else { return image }

        let add = CIFilter.additionCompositing()
        add.inputImage = tinted.cropped(to: image.extent)
        add.backgroundImage = image
        // Addition sums alpha as well (1+1=2), which poisons every blend
        // downstream of it — pin it back to opaque.
        return add.outputImage?.settingAlphaOne(in: image.extent) ?? image
    }

    func grain(_ image: CIImage, amount: Double, size: Double, scale: CGFloat,
               offset: CGPoint = .zero) -> CIImage {
        guard var noise = CIFilter.randomGenerator().outputImage else { return image }
        if offset != .zero {
            noise = noise.transformed(by: .init(translationX: offset.x, y: offset.y))
        }

        var plate = noise
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0,
                kCIInputContrastKey: 1.0,
            ])
        let radius = max(0.4, size * scale)
        plate = plate.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])

        // Center the plate on 0.5 gray, scaled by amount, then soft-light it in.
        let a = CGFloat(amount) * 0.9
        plate = plate.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: a, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: a, y: 0, z: 0, w: 0),
            // Alpha must come out exactly 1 (zero the row, bias w by 1) or the
            // soft-light blend goes off the rails in premultiplied space.
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0.5 - a / 2, y: 0.5 - a / 2, z: 0.5 - a / 2, w: 1),
        ])
        plate = plate.cropped(to: image.extent)

        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = plate
        blend.backgroundImage = image
        return blend.outputImage ?? image
    }

    #if canImport(UIKit)
    /// The same photograph on another film, small: what the film counter shows
    /// for each stock. The real pipeline, so the sample is the promise.
    func sample(of image: UIImage, on stock: FilmStock, maxDimension: CGFloat) -> UIImage? {
        guard let source = image.cgImage else { return nil }
        let full = CIImage(cgImage: source)
        let factor = min(1, maxDimension / max(full.extent.width, full.extent.height))
        let small = full.transformed(by: .init(scaleX: factor, y: factor))
        let frame = CGRect(x: 0, y: 0, width: small.extent.width.rounded(.down),
                           height: small.extent.height.rounded(.down))
        guard let print = context.createCGImage(apply(stock: stock, to: small.cropped(to: frame)),
                                                from: frame) else { return nil }
        return UIImage(cgImage: print)
    }

    /// Small preview render for gallery thumbnails and the fridge.
    func thumbnail(from developedData: Data, maxDimension: CGFloat = 480) -> UIImage? {
        guard let image = CIImage(data: developedData, options: [.applyOrientationProperty: true]) else { return nil }
        let factor = maxDimension / max(image.extent.width, image.extent.height)
        let scaled = image.transformed(by: .init(scaleX: factor, y: factor))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
    #endif
}
