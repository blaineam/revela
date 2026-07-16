// Bisect the pipeline: run known colors through each stage and print results.
import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins

@main
struct DebugCube {
    static func main() {
        let stock = FilmStock.stock(for: "sungold200")
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CIContext()

        // Sample the LUT data directly at the mid-gray grid point.
        let data = CubeBuilder.cubeData(for: stock)
        let n = CubeBuilder.dimension
        let mid = n / 2
        let idx = ((mid * n + mid) * n + mid) * 4
        data.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
            let f = ptr.bindMemory(to: Float.self)
            print("LUT@mid-gray:", f[idx], f[idx + 1], f[idx + 2], f[idx + 3])
        }

        func probe(_ label: String, r: CGFloat, g: CGFloat, b: CGFloat,
                   stage: (CIImage) -> CIImage) {
            let color = CIImage(color: CIColor(red: r, green: g, blue: b,
                                               colorSpace: colorSpace)!)
                .cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
            let out = stage(color)
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(out, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 4, y: 4, width: 1, height: 1),
                           format: .RGBA8, colorSpace: colorSpace)
            print(String(format: "%@ in(%.2f %.2f %.2f) -> out(%.3f %.3f %.3f)",
                         label, r, g, b,
                         Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255))
        }

        func cubeOnly(_ image: CIImage) -> CIImage {
            let cube = CIFilter.colorCubeWithColorSpace()
            cube.inputImage = image
            cube.cubeDimension = Float(CubeBuilder.dimension)
            cube.cubeData = CubeBuilder.cubeData(for: stock)
            cube.colorSpace = colorSpace
            return cube.outputImage ?? image
        }

        print("--- cube only (sungold200) ---")
        probe("gray  ", r: 0.5, g: 0.5, b: 0.5, stage: cubeOnly)
        probe("sky   ", r: 0.45, g: 0.62, b: 0.82, stage: cubeOnly)
        probe("white ", r: 1.0, g: 0.98, b: 0.92, stage: cubeOnly)
        probe("skin  ", r: 0.87, g: 0.68, b: 0.55, stage: cubeOnly)

        print("--- full pipeline (sungold200) ---")
        probe("gray  ", r: 0.5, g: 0.5, b: 0.5) { FilmRenderer.shared.apply(stock: stock, to: $0) }
        probe("sky   ", r: 0.45, g: 0.62, b: 0.82) { FilmRenderer.shared.apply(stock: stock, to: $0) }
        probe("white ", r: 1.0, g: 0.98, b: 0.92) { FilmRenderer.shared.apply(stock: stock, to: $0) }

        print("--- composed bisection (sungold200 base) ---")
        var noGrainNoVig = stock; noGrainNoVig.grainAmount = 0; noGrainNoVig.vignette = 0
        var onlyGrain = stock; onlyGrain.halation = 0; onlyGrain.vignette = 0
        var onlyVig = stock; onlyVig.halation = 0; onlyVig.grainAmount = 0
        probe("cube+halation", r: 0.5, g: 0.5, b: 0.5) { FilmRenderer.shared.apply(stock: noGrainNoVig, to: $0) }
        probe("cube+grain   ", r: 0.5, g: 0.5, b: 0.5) { FilmRenderer.shared.apply(stock: onlyGrain, to: $0) }
        probe("cube+vignette", r: 0.5, g: 0.5, b: 0.5) { FilmRenderer.shared.apply(stock: onlyVig, to: $0) }
        stageProbes()
    }
}

extension DebugCube {
    static func stageProbes() {
        let stock = FilmStock.stock(for: "sungold200")
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CIContext()

        func probe(_ label: String, stage: (CIImage) -> CIImage) {
            let color = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5,
                                               colorSpace: colorSpace)!)
                .cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
            let out = stage(color)
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(out, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 32, y: 32, width: 1, height: 1),
                           format: .RGBA8, colorSpace: colorSpace)
            print(String(format: "%@ gray0.5 -> (%.3f %.3f %.3f)", label,
                         Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255))
        }

        print("--- stage isolation (64x64 gray) ---")
        probe("halation") { FilmRenderer.shared.halation($0, strength: 0.05, scale: 1) }
        probe("grain    ") { FilmRenderer.shared.grain($0, amount: 0.16, size: 0.9, scale: 1) }
        probe("vignette ") {
            let vig = CIFilter.vignette()
            vig.inputImage = $0
            vig.intensity = Float(0.16 * 1.4)
            vig.radius = Float(1.6)
            return (vig.outputImage ?? $0).cropped(to: $0.extent)
        }
    }
}
