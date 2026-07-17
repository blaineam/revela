import SwiftUI

/// Real cabinet-projection depth for rounded boxes.
///
/// The old approach — a stack of offset silhouette shells in one tone —
/// reads as a smear because a real box lit from above shows two DISTINCT
/// faces: a bright top plane and a darker side plane, split exactly at the
/// silhouette tangents. These shapes trace the rounded-rect contour between
/// tangent angles and band it to the same contour pushed along the depth
/// vector, so the top face, the side face, and the corner edges all land
/// where a real box would put them.
///
/// Angle convention: y-down screen space, `point = center + r(cosθ, sinθ)`,
/// so 270° is the top of a corner arc, 0° the right, 90° the bottom.
enum ExtrusionGeometry {
    /// Polyline along a rounded-rect contour from `from`° to `to`°,
    /// clockwise through the top (270°) and right (360°) as needed.
    static func contour(rect: CGRect, radius: CGFloat,
                        from: CGFloat, to: CGFloat) -> [CGPoint] {
        let r = min(radius, min(rect.width, rect.height) / 2)
        var pts: [CGPoint] = []

        func arc(center: CGPoint, _ a: CGFloat, _ b: CGFloat) {
            let steps = max(2, Int(abs(b - a) / 6))
            for i in 0...steps {
                let t = a + (b - a) * CGFloat(i) / CGFloat(steps)
                let rad = t * .pi / 180
                pts.append(CGPoint(x: center.x + r * cos(rad),
                                   y: center.y + r * sin(rad)))
            }
        }

        let tl = CGPoint(x: rect.minX + r, y: rect.minY + r)
        let tr = CGPoint(x: rect.maxX - r, y: rect.minY + r)
        let br = CGPoint(x: rect.maxX - r, y: rect.maxY - r)

        // Walk the pieces that intersect [from, to], in contour order:
        // TL arc (180–270), top edge, TR arc (270–360), right edge,
        // BR arc (360–450).
        if from < 270 { arc(center: tl, max(from, 180), min(to, 270)) }
        if from <= 270 && to >= 270 {
            pts.append(CGPoint(x: rect.minX + r, y: rect.minY))
            pts.append(CGPoint(x: rect.maxX - r, y: rect.minY))
        }
        if to > 270 && from < 360 { arc(center: tr, max(from, 270), min(to, 360)) }
        if from <= 360 && to >= 360 {
            pts.append(CGPoint(x: rect.maxX, y: rect.minY + r))
            pts.append(CGPoint(x: rect.maxX, y: rect.maxY - r))
        }
        if to > 360 { arc(center: br, max(from - 360, 0) + 360 - 360, min(to - 360, 90)) }
        _ = br
        return pts
    }

    /// One point on the contour at a given angle (for connector lines).
    static func point(rect: CGRect, radius: CGFloat, at angle: CGFloat) -> CGPoint {
        let r = min(radius, min(rect.width, rect.height) / 2)
        let a = angle.truncatingRemainder(dividingBy: 360)
        let rad = a * .pi / 180
        let center: CGPoint
        switch a {
        case 180..<270: center = CGPoint(x: rect.minX + r, y: rect.minY + r)
        case 270..<360: center = CGPoint(x: rect.maxX - r, y: rect.minY + r)
        default:        center = CGPoint(x: rect.maxX - r, y: rect.maxY - r)
        }
        return CGPoint(x: center.x + r * cos(rad), y: center.y + r * sin(rad))
    }
}

/// The band between a contour segment and the same segment displaced by the
/// depth vector — one face of the extrusion.
struct ExtrusionBand: Shape {
    let radius: CGFloat
    let depth: CGSize          // e.g. (10, -8): right and up
    let fromAngle: CGFloat     // degrees, 180…450
    let toAngle: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        // The front face occupies the bottom-left of the padded rect.
        let front = CGRect(x: rect.minX, y: rect.minY + depth.height.magnitude,
                           width: rect.width - depth.width,
                           height: rect.height - depth.height.magnitude)
            .insetBy(dx: inset, dy: inset)
        let pts = ExtrusionGeometry.contour(rect: front, radius: radius,
                                            from: fromAngle, to: toAngle)
        guard pts.count > 1 else { return Path() }
        var p = Path()
        p.move(to: pts[0])
        for pt in pts.dropFirst() { p.addLine(to: pt) }
        for pt in pts.reversed() {
            p.addLine(to: CGPoint(x: pt.x + depth.width, y: pt.y + depth.height))
        }
        // Square left end-cap: when the band wraps the top-left corner, run
        // the closing edge vertically so no wedge of wall peeks between the
        // band and the front face's rounded corner.
        if fromAngle <= 200 {
            let front = pts[0]
            let back = CGPoint(x: front.x + depth.width, y: front.y + depth.height)
            p.addLine(to: CGPoint(x: front.x, y: back.y))
        }
        p.closeSubpath()
        return p
    }
}

/// The visible front-to-back corner edges — the lines that make it a box.
struct ExtrusionEdges: Shape {
    let radius: CGFloat
    let depth: CGSize
    let angles: [CGFloat]

    func path(in rect: CGRect) -> Path {
        let front = CGRect(x: rect.minX, y: rect.minY + depth.height.magnitude,
                           width: rect.width - depth.width,
                           height: rect.height - depth.height.magnitude)
        var p = Path()
        for a in angles {
            let pt = ExtrusionGeometry.point(rect: front, radius: radius, at: a)
            p.move(to: pt)
            p.addLine(to: CGPoint(x: pt.x + depth.width, y: pt.y + depth.height))
        }
        return p
    }
}

/// A rounded box with believable depth: bright top plane, darker side
/// plane, corner edges, and your artwork on the front face.
struct ExtrudedBox<Front: View>: View {
    let size: CGSize           // the FRONT face size
    let radius: CGFloat
    var depth: CGSize = CGSize(width: 9, height: -7)
    let top: Color
    let side: Color
    var edgeOpacity: Double = 0.22
    @ViewBuilder let front: () -> Front

    private var total: CGSize {
        CGSize(width: size.width + depth.width,
               height: size.height + depth.height.magnitude)
    }
    /// Where the top face hands off to the side face: the top-right arc's
    /// midpoint, biased by the depth direction.
    private var splitAngle: CGFloat {
        let d = atan2(depth.height, depth.width) * 180 / .pi   // ≈ -38°
        return 360 + d   // the arc angle whose normal points along depth
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Top plane, catching the room light. It starts exactly at the
            // left silhouette tangent (230°, where the corner edge line is
            // drawn) so its closing edge miters along the depth vector —
            // starting earlier grows a square tab above the rounded corner.
            ExtrusionBand(radius: radius, depth: depth,
                          fromAngle: 230, toAngle: splitAngle, inset: -0.8)
                .fill(top)
            // Side plane, turned away from it
            ExtrusionBand(radius: radius, depth: depth,
                          fromAngle: splitAngle, toAngle: 415, inset: -0.8)
                .fill(side)
            // Corner edges: silhouette tangents + the top/side crease
            ExtrusionEdges(radius: radius, depth: depth,
                           angles: [230, splitAngle, 410])
                .stroke(.black.opacity(edgeOpacity), lineWidth: 0.8)
            // Back rim highlight along the top plane's far edge
            ExtrusionBand(radius: radius, depth: depth,
                          fromAngle: 240, toAngle: splitAngle - 6, inset: 0)
                .stroke(.white.opacity(0.14), lineWidth: 0.8)
                .offset(x: depth.width, y: depth.height)
                .mask(Rectangle().frame(height: depth.height.magnitude + 8)
                    .frame(maxHeight: .infinity, alignment: .top))
            front()
                .frame(width: size.width, height: size.height)
        }
        .frame(width: total.width, height: total.height, alignment: .bottomLeading)
    }
}
