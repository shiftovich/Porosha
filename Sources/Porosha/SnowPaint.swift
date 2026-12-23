import CoreGraphics
import Foundation

/// All coordinates use the same lower-left origin as the desktop.
enum SnowPaint {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func ink(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }
    private static func paper(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
    }
    private static func ramp(_ colors: [CGColor], _ stops: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
    }
    private static func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: x, y: y+r))
        for end in [CGPoint(x: x+r*0.8, y: y), CGPoint(x: x, y: y-r),
                    CGPoint(x: x-r*0.8, y: y), CGPoint(x: x, y: y+r)] {
            p.addQuadCurve(to: end, control: CGPoint(x: x, y: y))
        }
        return p
    }

    /// Keep seven shared, premultiplied textures irrespective of the number of particles.
    private static let textures = (0...6).map(drawParticle)
    static func flake(style: Int) -> CGImage {
        textures[textures.indices.contains(style) ? style : 3]
    }

    private static func drawParticle(_ style: Int) -> CGImage {
        let c = paper(80, 80)!
        c.translateBy(x: 40, y: 40)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        func radial(_ shades: [CGColor], _ stops: [CGFloat], _ radius: CGFloat = 40) {
            c.drawRadialGradient(ramp(shades, stops), startCenter: .zero, startRadius: 0,
                                 endCenter: .zero, endRadius: radius, options: [])
        }
        switch style {
        case 0...2:
            // Each arm is a complete motif repeated around a sixfold axis. Its branches
            // have rounded ends so the arms stay legible even at 9 logical points.
            let path = CGMutablePath()
            for k in 0..<6 {
                let angle = CGFloat(k) * .pi / 3 + CGFloat(style) * .pi / 12
                let rotation = CGAffineTransform(rotationAngle: angle)
                func line(_ points: [(CGFloat,CGFloat)]) {
                    path.addLines(between: points.map { CGPoint(x:$0.0,y:$0.1).applying(rotation) })
                }
                if style == 0 {
                    line([(0,0),(0,33)])
                    line([(-8.5,27),(0,19),(8.5,27)])
                    line([(-5.5,17),(0,12),(5.5,17)])
                } else if style == 1 {
                    line([(0,10),(0,32)])
                    line([(0,11),(9.53,5.5)])
                    line([(-10.5,25),(0,17.5),(10.5,25)])
                    let end = CGPoint(x: 0, y: 32).applying(rotation)
                    path.addEllipse(in: CGRect(x:end.x-2, y:end.y-2, width:4, height:4))
                } else {
                    line([(0,0),(0,12),(-6.5,21),(0,33),(6.5,21),(0,12)])
                    line([(0,13),(11.25,6.5)])
                }
            }
            let weight: CGFloat = style == 0 ? 4.8 : 4.2
            for (width,color) in [(weight+4,ink(0x396D9A,0.21)),(weight+1.2,ink(0xBDEAFF,0.86)),
                                  (weight,ink(0xFFFFFF))] {
                c.setStrokeColor(color)
                c.setLineWidth(width)
                c.addPath(path)
                c.strokePath()
            }
            c.setFillColor(ink(0xFFFFFF))
            c.fillEllipse(in: CGRect(x:-4,y:-4,width:8,height:8))
        case 3:
            radial([ink(0xFFFFFF),ink(0xFFFFFF,0.99),ink(0xE6F7FF,0.94),ink(0x6DA0CE,0.43),ink(0x4C83B6,0)],
                   [0,0.38,0.57,0.69,1])
        case 4:
            radial([ink(0xFFFFFF),ink(0xFFFFFF),ink(0xE2F3FF,0.9),ink(0x5E93B1,0.07),ink(0x5E93B1,0)],
                   [0,0.52,0.71,0.93,1])
        case 5:
            // Rounded chunks retain a little blue shade as they fall from ledges.
            let p = CGMutablePath()
            for j in 0...48 {
                let t = CGFloat(j) * .pi / 24
                let radius = 30 + 2.5*cos(3*t) + 1.9*sin(5*t) + 1.2*cos(8*t)
                let pt = CGPoint(x: radius*cos(t), y: radius*sin(t)*0.79)
                if j == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            c.setStrokeColor(ink(0x5783AE,0.42))
            c.setLineWidth(3.2)
            c.addPath(p)
            c.strokePath()
            c.addPath(p)
            c.clip()
            c.drawRadialGradient(ramp([ink(0xFFFFFF),ink(0xF7FCFF),ink(0x99C5EA)],[0,0.52,1]),
                                 startCenter: CGPoint(x:-10,y:10), startRadius: 0,
                                 endCenter: .zero, endRadius: 35, options: [.drawsAfterEndLocation])
        default:
            radial([ink(0xFFFFFF),ink(0xD3FCFF,0.74),ink(0x9FEDFF,0.29),ink(0x7ECAFF,0)],[0,0.13,0.37,1])
            c.setFillColor(ink(0xFFFFFF))
            c.addPath(star(0,0,39))
            c.fillPath()
        }
        return c.makeImage()!
    }

    /// Shade the exposed columns directly. The core is opaque, so most pixels
    /// need a single lookup rather than per-layer gradient and mask passes.
    private static let bankPalette: [[UInt32]] = (1...32).map { depth in
        (0...64).map { index in
            let fraction = CGFloat(index) / 64
            let sky = pow(1-fraction,1.65)
            let shade = 0.73 + 0.27 * min(1, CGFloat(depth)/9)
            let red = 252 - Int(94 * sky * shade)
            let green = 254 - Int(56 * sky * shade)
            let blue = 255 - Int(21 * sky * shade)
            return rgba(red,green,blue,255)
        }
    }

    /// The bitmap stores premultiplied RGBA, in that order in memory.
    private static func rgba(_ red: Int, _ green: Int, _ blue: Int, _ alpha: Int) -> UInt32 {
        let rgb = UInt32(red) | (UInt32(green) << 8) | (UInt32(blue) << 16)
        return (rgb | UInt32(alpha) << 24).littleEndian
    }

    /// The foot of the snow is exactly three points above the bottom of this strip.
    /// Sample a quadratic spline at pixel centres, never crossing a hidden column.
    static func cornice(heights: [Float], visible: [Bool], step: CGFloat, scale: CGFloat, seed: Int) -> CGImage? {
        guard !heights.isEmpty, visible.count == heights.count, step > 0, step.isFinite, (0.25...4).contains(scale),
              heights.indices.contains(where: { visible[$0] && heights[$0] > 0.09 }) else { return nil }
        let pixelsWide = CGFloat(heights.count) * step * scale
        guard pixelsWide >= 1 && pixelsWide < 1_000_000 else { return nil }
        let width = Int(pixelsWide.rounded())
        let rows = Int((40 * scale).rounded())
        guard let c = paper(width,rows), let data = c.data else { return nil }
        let stride = c.bytesPerRow / 4
        let pixels = data.assumingMemoryBound(to: UInt32.self)
        let foot = Int((3 * scale).rounded())
        func height(_ j: Int) -> CGFloat {
            guard j >= 0 && j < heights.count && visible[j] && heights[j] > 0.09 else { return 0 }
            return min(32,CGFloat(heights[j]))
        }
        // y addresses run down in a bitmap. The drawing origin stays at bottom left.
        let snow = bankPalette
        let shadow: [UInt32] = (0..<foot).map { y in
            let v = (CGFloat(y)+0.5) / CGFloat(foot)
            let a = Int(103*v*v)
            return rgba(a/5,a/3,a/2,a)
        }
        let stepPixels = step*scale
        let onePixel = 1/scale
        let sparklePaths = CGMutablePath()
        for i in heights.indices {
            let h = height(i)
            guard h > 0 else { continue }
            let left = height(i-1), right = height(i+1)
            let x0 = CGFloat(i)*stepPixels
            let l = min(width, Int(x0.rounded())), r = min(width,Int((x0+stepPixels).rounded()))
            var hash = UInt64(truncatingIfNeeded: seed) &+ UInt64(i) &* 0x9E3779B97F4A7C15
            hash = (hash ^ (hash >> 30)) &* 0xBF58476D1CE4E5B9
            hash = (hash ^ (hash >> 27)) &* 0x94D049BB133111EB
            hash ^= hash >> 31
            if h > 5 && left > 0 && right > 0 && hash % 23 == 0 {
                let x = (CGFloat(i)+0.5)*step
                let y = 3 + min(h*0.50, (left+h*6+right)*0.125) - 0.25
                sparklePaths.addPath(star(x,y,min(1.7,step * 0.59)))
            }
            for x in l..<r {
                let t = min(1,max(0,(CGFloat(x)+0.5-x0)/stepPixels))
                let from = left == 0 ? 0 : (left+h)*0.5
                let to = right == 0 ? 0 : (right+h)*0.5
                let peak = (1-t)*(1-t)*from + 2*t*(1-t)*h + t*t*to
                let palette = snow[max(0, min(31,Int(peak)-1))]
                let column = pixels + (rows-1)*stride + x
                for y in 0..<foot { column[-y*stride] = shadow[y] }
                let top = min(rows-foot,Int(ceil((peak+0.85)*scale)))
                let stepRatio = 64 * onePixel / max(0.1, peak)
                let sparkle = (hash >> 42) % 5 == 0 && x == l + 1
                let glintRow = Int(CGFloat(hash & 255)/255 * 0.88*peak*scale)
                for y in 0..<top {
                    let z = (CGFloat(y)+0.5)*onePixel
                    let d = peak-z
                    let pixel: UInt32
                    if d >= 1.1 {
                        let index = min(64, Int((CGFloat(y)+0.5)*stepRatio))
                        pixel = (sparkle && y == glintRow) ? 0xFFFFFFFF : palette[index]
                    } else if d >= 0.5 * onePixel {
                        pixel = 0xFFFFFFFF
                    } else {
                        let coverage = min(1, max(0, 1 + d / 0.85))
                        let white = Int(255 * max(0, 0.5 + d * scale))
                        let alpha = Int(170 * coverage * (1 - CGFloat(white) / 255))
                        pixel = rgba(white+alpha*33/100, white+alpha*51/100, white+alpha*65/100,
                                     alpha+white)
                    }
                    column[-(y+foot)*stride] = pixel
                }
            }
        }
        if !sparklePaths.isEmpty {
            c.scaleBy(x:scale,y:scale)
            c.setFillColor(ink(0xFFFFFF))
            c.addPath(sparklePaths)
            c.fillPath()
        }
        return c.makeImage()
    }
}
