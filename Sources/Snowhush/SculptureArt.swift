import CoreGraphics
import Foundation

/// Cached by the overlay. The origin is the point of contact with the drift, in y-up screen coordinates.
enum SculptureArt {
    static func render(radii: [CGFloat], variant: Int, scale: CGFloat) -> (image: CGImage, anchor: CGPoint) {
        let r = radii.prefix(3).map { min(40, max(1, $0)) }
        let base = r.first ?? 1
        var y = [base]
        for i in r.indices.dropFirst() { y.append(y[i - 1] + 0.87 * (r[i - 1] + r[i])) }
        let complete = r.count == 3
        let head = r.last ?? 1
        let margin = complete ? max(base * 1.26, r[1] * 2.15, head * 1.65) : base * 1.25
        let anchor = CGPoint(x: ceil(margin + 2), y: ceil(base * 0.23 + 1))
        let size = CGSize(width: anchor.x * 2, height: ceil(anchor.y + y.last! + head * (complete ? 2.28 : 1.08) + 1))
        let density = min(max(scale, 1), 4)
        let c = CGContext(data: nil, width: Int(ceil(size.width * density)), height: Int(ceil(size.height * density)),
                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: density, y: density)
        c.translateBy(x: anchor.x, y: anchor.y)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        let style = Int(variant.magnitude % 6)
        let ink = Brush(c: c, style: style)
        if complete { ink.arms(at: y[1], radius: r[1]) }
        for i in r.indices {
            ink.ball(at: y[i], radius: r[i], over: i == 0 ? nil : r[i-1], seed: variant &+ i)
        }
        if complete {
            ink.buttons(at: y[1], radius: r[1])
            ink.scarf(at: y[2] - 0.8 * head, radius: head * 0.65 + r[1] * 0.35)
            c.translateBy(x: 0, y: y[2])
            c.scaleBy(x: head, y: head)
            ink.face()
            ink.hat()
        }
        return (c.makeImage()!, anchor)
    }

    private struct Brush {
        let c: CGContext
        let style: Int
        var palette: (bright: Int, wool: Int, dark: Int) {
            switch style % 3 {
            case 0: (0xFF7560, 0xEA3142, 0x9C1940)
            case 1: (0x36D7D1, 0x009BA9, 0x055483)
            default: (0xB997FF, 0x7952D2, 0x40267D)
            }
        }

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255,
                    blue: CGFloat(rgb & 255)/255, alpha: alpha)
        }
        func gradient(_ colors: [CGColor]) -> CGGradient {
            CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
        }
        func sphere(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rgb: Int, _ alpha: CGFloat = 1) {
            c.setFillColor(color(rgb, alpha))
            c.fillEllipse(in: CGRect(x: x-rx, y: y-ry, width: 2*rx, height: 2*ry))
        }
        func stroke(_ path: CGPath, _ width: CGFloat, _ rgb: Int, _ alpha: CGFloat = 1) {
            c.addPath(path)
            c.setStrokeColor(color(rgb, alpha))
            c.setLineWidth(width)
            c.strokePath()
        }
        func fill(_ path: CGPath, _ shades: [Int], _ x1: CGFloat, _ x2: CGFloat) {
            c.saveGState()
            c.addPath(path)
            c.clip()
            c.drawLinearGradient(gradient(shades.map { color($0) }), start: pt(x1,0), end: pt(x2,0),
                                 options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
            c.restoreGState()
        }
        func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rgb: Int, _ strength: CGFloat) {
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.scaleBy(x: rx, y: ry)
            c.drawRadialGradient(gradient([color(rgb,strength), color(rgb,0)]),
                                 startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            c.restoreGState()
        }

        func ball(at y: CGFloat, radius r: CGFloat, over lower: CGFloat?, seed: Int) {
            c.saveGState()
            c.translateBy(x: 0, y: y)
            c.scaleBy(x: r, y: r)
            if let lower {
                // A contact shadow cast on the next ball down.
                glow(0.035, -0.88, min(0.84, lower/r * 0.77), 0.30, 0x244772, 0.55)
            } else {
                glow(0.04, -0.985, 1.12, 0.18, 0x214478, 0.35)
            }
            let outline = CGMutablePath()
            var previous = pt(1, 0)
            let phase = CGFloat(seed % 17)
            for i in 0...40 {
                let angle = .pi * 2 * CGFloat(i)/40
                let d = 1 + 0.012 * sin(7 * angle + phase) + 0.009 * cos(11 * angle - phase)
                let p = pt(cos(angle)*d, sin(angle)*d)
                if i == 0 { outline.move(to: p) } else {
                    outline.addQuadCurve(to: pt((p.x + previous.x)/2, (p.y + previous.y)/2), control: previous)
                }
                previous = p
            }
            outline.closeSubpath()
            stroke(outline, 1.25/r, 0x5985A9, 0.54)
            c.addPath(outline)
            c.clip()
            let snow = gradient([color(0xFFFFFF), color(0xF8FDFF), color(0xE4F4FF), color(0xB0D6F7), color(0x89B1DD)])
            c.drawRadialGradient(snow, startCenter: pt(-0.32,0.44), startRadius: 0.14,
                                 endCenter: pt(-0.27,0.35), endRadius: 1.42, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            stroke(outline, max(0.07, 1.35/r), 0xF2FCFF, 0.7)
            // Deterministic flecks avoid shimmering as the ball grows.
            var n = UInt64(truncatingIfNeeded: seed)
            func sample() -> CGFloat {
                n = n &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(n >> 48) / 65536
            }
            for i in 0..<74 {
                let x = sample()*2-1, z = sample()*2-1
                if x*x + z*z > 0.94 { continue }
                let d = 0.016 + 0.031 * sample()
                sphere(x, z, d, d*0.79, i % 3 == 0 ? 0x599ED0 : 0xFFFFFF, i % 3 == 0 ? 0.15 : 0.68)
            }
            c.restoreGState()
        }

        func arms(at y: CGFloat, radius r: CGFloat) {
            for sign: CGFloat in [-1,1] {
                c.saveGState()
                c.translateBy(x: 0, y: y)
                c.scaleBy(x: sign*r, y: r)
                let up = sign == (style % 2 == 0 ? 1 : -1)
                let arm = CGMutablePath()
                let bend: CGFloat = up ? 0.56 : 0.32
                let tip: CGFloat = up ? 1.25 : 0.48
                arm.move(to: pt(0.78,-0.02))
                arm.addLine(to: pt(1.35,bend))
                arm.addLine(to: pt(1.82,tip))
                arm.move(to: pt(1.55, bend + (tip-bend)*0.42))
                arm.addLine(to: pt(1.55, tip + 0.14))
                arm.move(to: pt(1.63,bend + (tip-bend)*0.59))
                arm.addLine(to: pt(1.97, tip-0.34))
                stroke(arm, max(0.138, 1.4/r), 0x462633)
                stroke(arm, 0.07, 0xA95A2F)
                c.restoreGState()
            }
        }
        func coal(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            sphere(x+0.01, y-0.03, r*1.15, r*1.2, 0x426495, 0.21)
            sphere(x, y, r, r*1.08, 0x162B41)
            sphere(x - r*0.29, y + r*0.34, r*0.26, r*0.24, 0xFFFFFF, 0.9)
        }
        func buttons(at y: CGFloat, radius r: CGFloat) {
            c.saveGState()
            c.translateBy(x: 0, y: y)
            c.scaleBy(x: r, y: r)
            coal(0, 0.16, 0.105)
            coal(0, -0.30, 0.105)
            c.restoreGState()
        }
        func scarf(at y: CGFloat, radius r: CGFloat) {
            c.saveGState()
            c.translateBy(x: 0, y: y)
            c.scaleBy(x: style % 2 == 0 ? r : -r, y: r)
            let p = palette
            let tail = CGMutablePath()
            tail.move(to: pt(-0.5,0))
            tail.addCurve(to: pt(-1.04,-1.04), control1: pt(-0.84,-0.15), control2: pt(-0.68,-0.83))
            let trim = CGMutablePath()
            trim.move(to: pt(-1.11,-0.7))
            trim.addLine(to: pt(-0.81,-0.88))
            let band = CGMutablePath()
            band.move(to: pt(-0.85,0.055))
            band.addQuadCurve(to: pt(0.85,0.055), control: pt(-0.06,-0.27))
            c.saveGState()
            c.translateBy(x: 0.03, y: -0.075)
            stroke(tail, 0.42, 0x2E5484, 0.34)
            stroke(band, 0.43, 0x2E5484, 0.34)
            c.restoreGState()
            stroke(tail, 0.39, p.dark)
            stroke(tail, 0.31, p.wool)
            stroke(trim, 0.092, 0xFFDC94)
            stroke(band, 0.40, p.dark)
            c.translateBy(x: 0, y: 0.038)
            stroke(band, 0.33, p.wool)
            c.translateBy(x: 0, y: 0.08)
            stroke(band, 0.12, p.bright)
            c.restoreGState()
        }
        func face() {
            c.saveGState()
            if style % 2 == 1 { c.scaleBy(x: -1, y: 1) }
            for sign: CGFloat in [-1, 1] {
                glow(sign*0.60, -0.16, 0.29, 0.22, 0xFF726D, 0.72)
                coal(sign*0.355, 0.13, 0.132)
            }
            let smile = CGMutablePath()
            smile.move(to: pt(-0.29,-0.32))
            smile.addQuadCurve(to: pt(0.27,-0.34), control: pt(-0.03,-0.60))
            stroke(smile, 0.089, 0x294766)
            let nose = CGMutablePath()
            nose.move(to: pt(-0.04,0.04))
            nose.addQuadCurve(to: pt(0.53,-0.14), control: pt(0.21,0.02))
            nose.addQuadCurve(to: pt(0,-0.25), control: pt(0.22,-0.24))
            nose.addCurve(to: pt(-0.04,0.04), control1: pt(-0.19,-0.29), control2: pt(-0.23,0.04))
            nose.closeSubpath()
            stroke(nose, 0.055, 0xD65712)
            fill(nose, [0xFFB72F,0xFF7515,0xEE500A], -0.18,0.5)
            c.restoreGState()
        }
        func hat() {
            c.rotate(by: style % 2 == 0 ? 0.115 : -0.11)
            let p = palette
            let brim = CGMutablePath()
            brim.move(to: pt(-0.90,0.61))
            brim.addQuadCurve(to: pt(0.90,0.61), control: pt(0,0.47))
            if style % 3 == 1 {
                let crown = CGPath(roundedRect: CGRect(x: -0.77, y: 0.62, width: 1.54, height: 1.02),
                                   cornerWidth: 0.13, cornerHeight: 0.13, transform: nil)
                fill(crown, [0x162841,0x37537C,0x20375C,0x0F1931], -0.77,0.77)
                stroke(crown, 0.05, 0x607D9F, 0.8)
                c.setFillColor(color(p.bright))
                c.fill(CGRect(x: -0.775, y: 0.68, width: 1.55, height: 0.26))
                brim.addLine(to: pt(1.22,0.63))
                brim.move(to: pt(-0.90,0.61))
                brim.addLine(to: pt(-1.22,0.63))
                stroke(brim, 0.29, 0x759CB0, 0.6)
                stroke(brim, 0.21, 0x17283D)
            } else {
                let cap = CGMutablePath()
                cap.move(to: pt(-0.97,0.65))
                cap.addCurve(to: pt(0.97,0.65), control1: pt(-1.03,1.95), control2: pt(0.90,1.96))
                cap.closeSubpath()
                fill(cap, [p.wool,p.bright,p.wool,p.dark], -1,1)
                let trim = CGMutablePath()
                trim.move(to: pt(-0.85,1.06))
                trim.addQuadCurve(to: pt(0.83,1.06), control: pt(-0.08,0.85))
                stroke(trim, 0.10, 0xFFE89A)
                sphere(-0.14,1.77,0.30,0.29,0x89ABC5)
                sphere(-0.17,1.81,0.28,0.27,0xF7FCFF)
                stroke(brim, 0.41, p.dark)
                c.translateBy(x: 0,y: 0.05)
                stroke(brim, 0.30, p.wool)
                c.translateBy(x: 0,y: 0.09)
                stroke(brim, 0.087, p.bright)
            }
        }
    }
}
