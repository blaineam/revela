// Headless harness: renders a synthetic test scene through the real pipeline
// (CubeBuilder + FilmRenderer) for every stock, so tunings can be eyeballed
// without a device.
//
// Build & run:
//   swiftc -O scripts/pipeline_preview.swift \
//     Revela/Sources/Pipeline/CubeBuilder.swift \
//     Revela/Sources/Pipeline/FilmRenderer.swift \
//     Revela/Sources/Models/FilmStock.swift \
//     -o /tmp/revela-preview && /tmp/revela-preview /tmp/revela-pipeline
import Foundation
import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@main
struct PipelinePreview {
    static func main() {
        let outDir = CommandLine.arguments.count > 1
            ? CommandLine.arguments[1] : "/tmp/revela-pipeline"
        try? FileManager.default.createDirectory(
            atPath: outDir, withIntermediateDirectories: true)

        let scene = makeTestScene(width: 1512, height: 1008)
        let context = CIContext()
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

        write(context: context, image: CIImage(cgImage: scene),
              to: "\(outDir)/_original.png", colorSpace: colorSpace)

        for stock in FilmStock.catalog {
            let input = CIImage(cgImage: scene)
            let output = FilmRenderer.shared.apply(stock: stock, to: input)
            write(context: context, image: output,
                  to: "\(outDir)/\(stock.id).png", colorSpace: colorSpace)
            print("rendered \(stock.id)")
        }
    }

    static func write(context: CIContext, image: CIImage, to path: String,
                      colorSpace: CGColorSpace) {
        guard let cg = context.createCGImage(image, from: image.extent) else {
            print("render failed: \(path)"); return
        }
        let url = URL(fileURLWithPath: path) as CFURL
        guard let dest = CGImageDestinationCreateWithURL(
            url, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, cg, nil)
        CGImageDestinationFinalize(dest)
    }

    /// A scene with everything a stock can get wrong: sky gradient, a hot
    /// highlight (halation), skin tone, foliage, primaries, deep shadow with
    /// detail, and fine lines (grain legibility).
    static func makeTestScene(width: Int, height: Int) -> CGImage {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: width, height: height,
                            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let w = CGFloat(width), h = CGFloat(height)

        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
            CGColor(colorSpace: colorSpace, components: [r, g, b, 1])!
        }

        // Sky gradient
        let sky = CGGradient(colorsSpace: colorSpace,
                             colors: [color(0.45, 0.62, 0.82), color(0.85, 0.80, 0.70)] as CFArray,
                             locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: h),
                               end: CGPoint(x: 0, y: h * 0.45), options: [])

        // Hot sun — near-clipping highlight for halation
        ctx.setFillColor(color(1.0, 0.98, 0.92))
        ctx.fillEllipse(in: CGRect(x: w * 0.72, y: h * 0.72, width: w * 0.09, height: w * 0.09))

        // Ground
        ctx.setFillColor(color(0.32, 0.38, 0.22))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.45))

        // Patch row: skin, foliage, red, blue, neutral gray steps
        let patches: [(CGFloat, CGFloat, CGFloat)] = [
            (0.87, 0.68, 0.55), (0.22, 0.48, 0.20), (0.75, 0.15, 0.12),
            (0.12, 0.25, 0.65), (0.18, 0.18, 0.18), (0.5, 0.5, 0.5), (0.85, 0.85, 0.85),
        ]
        let pw = w / CGFloat(patches.count)
        for (i, p) in patches.enumerated() {
            ctx.setFillColor(color(p.0, p.1, p.2))
            ctx.fill(CGRect(x: CGFloat(i) * pw, y: h * 0.22, width: pw, height: h * 0.18))
        }

        // Deep shadow box with faint detail
        ctx.setFillColor(color(0.05, 0.05, 0.06))
        ctx.fill(CGRect(x: 0, y: 0, width: w * 0.5, height: h * 0.2))
        ctx.setFillColor(color(0.10, 0.10, 0.11))
        ctx.fill(CGRect(x: w * 0.05, y: h * 0.04, width: w * 0.16, height: h * 0.10))

        // Fine lines for grain/sharpness reading
        ctx.setStrokeColor(color(0.95, 0.95, 0.95))
        ctx.setLineWidth(2)
        for i in 0..<12 {
            let x = w * 0.55 + CGFloat(i) * 8
            ctx.move(to: CGPoint(x: x, y: h * 0.02))
            ctx.addLine(to: CGPoint(x: x, y: h * 0.18))
        }
        ctx.strokePath()

        return ctx.makeImage()!
    }
}
