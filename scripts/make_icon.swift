// Renders the Revela app icon — concept A, "The Reveal": a print surfacing
// in the developing tray under safelight ripples.
// Usage: swift scripts/make_icon.swift <output.png> [size]
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write("usage: make_icon.swift <output.png> [size]\n".data(using: .utf8)!)
    exit(1)
}
let outputPath = args[1]
let size = args.count > 2 ? Int(args[2]) ?? 1024 : 1024
let s = CGFloat(size) / 128.0   // design space is 128pt

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: 0, space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// Flip to top-left origin like the SVG mock.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}
let darkroom = rgba(0x17/255, 0x11/255, 0x0D/255)
let amber = rgba(0xF0/255, 0xA6/255, 0x3E/255)

// Background
ctx.setFillColor(darkroom)
ctx.fill(CGRect(x: 0, y: 0, width: 128 * s, height: 128 * s))

// Safelight glow, radial from upper left-of-center
let glowColors = [rgba(0xF0/255, 0xA6/255, 0x3E/255, 0.55),
                  rgba(0xF0/255, 0xA6/255, 0x3E/255, 0.12),
                  rgba(0xF0/255, 0xA6/255, 0x3E/255, 0.0)] as CFArray
let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0, 0.55, 1])!
ctx.drawRadialGradient(glow,
                       startCenter: CGPoint(x: 38 * s, y: 16 * s), startRadius: 0,
                       endCenter: CGPoint(x: 38 * s, y: 16 * s), endRadius: 110 * s,
                       options: [])

// The print, tilted -4°, white border
ctx.saveGState()
ctx.translateBy(x: 64 * s, y: 72 * s)
ctx.rotate(by: -4 * .pi / 180)
ctx.translateBy(x: -64 * s, y: -72 * s)

let border = CGRect(x: 30 * s, y: 38 * s, width: 68 * s, height: 60 * s)
ctx.setFillColor(rgba(0xF2/255, 0xEA/255, 0xD8/255))
ctx.addPath(CGPath(roundedRect: border, cornerWidth: 3 * s, cornerHeight: 3 * s, transform: nil))
ctx.fillPath()

// Photo area: sunset gradient, developed at top, still latent at bottom
let photo = CGRect(x: 35 * s, y: 43 * s, width: 58 * s, height: 50 * s)
ctx.addPath(CGPath(roundedRect: photo, cornerWidth: 2 * s, cornerHeight: 2 * s, transform: nil))
ctx.clip()
let photoColors = [rgba(0xE8/255, 0x93/255, 0x4A/255),
                   rgba(0xB0/255, 0x5A/255, 0x34/255),
                   rgba(0x4A/255, 0x2E/255, 0x24/255),
                   rgba(0x24/255, 0x16/255, 0x12/255)] as CFArray
let photoGrad = CGGradient(colorsSpace: colorSpace, colors: photoColors,
                           locations: [0, 0.42, 0.60, 1])!
ctx.drawLinearGradient(photoGrad,
                       start: CGPoint(x: 0, y: photo.minY),
                       end: CGPoint(x: 0, y: photo.maxY), options: [])

// Sun
ctx.setFillColor(rgba(0xF4/255, 0xC4/255, 0x6A/255, 0.92))
ctx.fillEllipse(in: CGRect(x: (56 - 7) * s, y: (58 - 7) * s, width: 14 * s, height: 14 * s))

// Undeveloped liquid line rolling across the lower print
ctx.setFillColor(rgba(0x24/255, 0x16/255, 0x12/255, 0.85))
let wave = CGMutablePath()
wave.move(to: CGPoint(x: 35 * s, y: 78 * s))
wave.addQuadCurve(to: CGPoint(x: 64 * s, y: 78 * s), control: CGPoint(x: 50 * s, y: 70 * s))
wave.addQuadCurve(to: CGPoint(x: 93 * s, y: 78 * s), control: CGPoint(x: 78 * s, y: 86 * s))
wave.addLine(to: CGPoint(x: 93 * s, y: 93 * s))
wave.addLine(to: CGPoint(x: 35 * s, y: 93 * s))
wave.closeSubpath()
ctx.addPath(wave)
ctx.fillPath()
ctx.restoreGState()

// Developer ripples below the print
func ripple(y: CGFloat, x0: CGFloat, x1: CGFloat, alpha: CGFloat) {
    ctx.setStrokeColor(rgba(0xF0/255, 0xA6/255, 0x3E/255, alpha))
    ctx.setLineWidth(2 * s)
    ctx.setLineCap(.round)
    let mid1 = x0 + (x1 - x0) * 0.25
    let mid2 = x0 + (x1 - x0) * 0.75
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x0 * s, y: y * s))
    path.addQuadCurve(to: CGPoint(x: (x0 + (x1 - x0) * 0.5) * s, y: y * s),
                      control: CGPoint(x: mid1 * s, y: (y - 5) * s))
    path.addQuadCurve(to: CGPoint(x: x1 * s, y: y * s),
                      control: CGPoint(x: mid2 * s, y: (y + 5) * s))
    ctx.addPath(path)
    ctx.strokePath()
}
ripple(y: 96, x0: 14, x1: 114, alpha: 0.5)
ripple(y: 106, x0: 20, x1: 108, alpha: 0.22)

_ = amber

let image = ctx.makeImage()!
let url = URL(fileURLWithPath: outputPath) as CFURL
let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else {
    FileHandle.standardError.write("failed to write \(outputPath)\n".data(using: .utf8)!)
    exit(1)
}
print("wrote \(outputPath) @ \(size)x\(size)")
