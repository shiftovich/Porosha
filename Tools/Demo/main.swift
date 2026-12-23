// A scripted desktop scene using the production motion and drawing routines.
// Window, mountain skyline and pointer exist only in this demonstration.
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

let w: CGFloat = 640
let h: CGFloat = 320
let c = CGContext(
    data: nil, width: Int(w * 2), height: Int(h * 2), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c.scaleBy(x: 2, y: 2)
func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255,
        alpha: a)
}
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rgb: Int, _ a: CGFloat = 1) {
    c.setFillColor(color(rgb, a))
    c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
}
func grad(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}
func gradient(_ colors: [Int], _ from: CGPoint, _ to: CGPoint) {
    c.drawLinearGradient(
        grad(colors.map { color($0) }), start: from, end: to,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rgb: Int, _ a: CGFloat = 1) {
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.scaleBy(x: rx, y: ry)
    c.drawRadialGradient(
        grad([color(rgb, a), color(rgb, 0)]), startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1,
        options: [])
    c.restoreGState()
}
var seed: UInt64 = 37417
func random() -> CGFloat {
    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return CGFloat(seed >> 48) / 65536
}
func fill(_ points: [CGPoint], _ rgb: Int, _ alpha: CGFloat = 1) {
    c.beginPath()
    c.addLines(between: points)
    c.closePath()
    c.setFillColor(color(rgb, alpha))
    c.fillPath()
}
gradient([0x0A2454, 0x347CAA, 0xA1CED5, 0xFBCC9F], p(360, h), p(415, 64))
glow(516, 235, 115, 106, 0xFFE6B8, 0.45)
glow(516, 235, 50, 50, 0xFFF0AF, 0.6)
ellipse(516, 235, 19, 19, 0xFFF6CF)
for _ in 0..<92 {
    let x = random() * w
    let y = h * 0.46 + random() * h * 0.54
    let r = random() * 0.9 + 0.22
    ellipse(x, y, r, r, 0xE4FBFF, random() * 0.85 + 0.14)
}
for index in 0..<3 {
    let points: [CGPoint] = (0...45).map {
        let x = CGFloat($0) * 15
        let y =
            CGFloat(155 - 30 * index) + 31 * sin(x * 0.018 + CGFloat(index) * 2.1) + 10 * sin(x * 0.06) + 12
            * random()
        return p(x, y)
    }
    fill(points + [p(670, 0), p(0, 0)], [0x5591B6, 0x1F5E8B, 0x0F355F][index], 0.86)
}
func tree(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat, _ rgb: Int) {
    let width = 0.19 * height
    let top = y + height
    for i in 0..<7 {
        let a = CGFloat(i) / 6
        let base = top - (0.34 + 0.66 * a) * height
        let r = width * (0.25 + 0.75 * a)
        fill([p(x, base + height * 0.34), p(x + r, base), p(x, base + 0.02 * height), p(x - r, base)], rgb)
    }
}
for _ in 0..<124 {
    let x = random() * w
    tree(x, 49 + sin(x * 0.016) * 24, 17 + random() * 30, 0x164877)
}
for _ in 0..<58 {
    let x = random() * w
    tree(x, 32 + cos(x * 0.01) * 14, 28 + random() * 67 + pow(abs(x - 360) / 350, 5) * 96, 0x0B2C51)
}

let sim = SnowSimulation(width: Float(w), height: Float(h), snowfall: .heavy, seed: 48712)
sim.wind = 0.55
sim.primingSnow()
let far = SnowSimulation(width: Float(w), height: Float(h), snowfall: .heavy, seed: 98635)
far.primingSnow()
far.shaping = true
let craft = SnowWorkshop(sim)
var window = WindowSurface(id: 45, frame: CGRect(x: 20, y: -40, width: 600, height: 114))
sim.updateWindows([window], interval: 1 / 60)
let bed = sim.snowBeds.last!
for i in 0..<bed.count {
    let x = bed.centerX(i)
    bed.set(i, 10.7 + 1.22 * sin(x * 0.040) + 0.43 * cos(x * 0.150))
}
bed.refreshTop()
sim.shaping = true
for _ in 0..<18 { sim.step(dt: 1 / 60, cursor: .zero) }

func drawWindow() {
    c.saveGState()
    defer { c.restoreGState() }
    let card = CGPath(roundedRect: window.frame, cornerWidth: 18, cornerHeight: 18, transform: nil)
    c.addPath(card)
    c.setFillColor(color(0x0B2449, 0.93))
    c.fillPath()
    c.addPath(card)
    c.setLineWidth(1.35)
    c.setStrokeColor(color(0xB2DBF5, 0.55))
    c.strokePath()
    c.translateBy(x: window.frame.minX - 20, y: window.frame.maxY - 74)
    for (i, rgb) in [0xFF7268, 0xFFCC52, 0x5EDD80].enumerated() {
        ellipse(42 + 16 * CGFloat(i), 35, 5.2, 5.2, rgb)
    }
}
let backdrop = c.makeImage()!
func caption(_ text: String) {
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: window.frame.minX - 20, y: window.frame.maxY - 74)
    let f = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, 16, nil)
    let attr = NSAttributedString(string: text, attributes: [.font: f, .foregroundColor: NSColor.white])
    let line = CTLineCreateWithAttributedString(attr)
    let dw = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    c.textMatrix = .identity
    c.textPosition = p((w - dw) * 0.5, 29.5)
    CTLineDraw(line, c)
}
func drawCursor(_ pointer: SIMD2<Float>, _ held: Bool, _ option: Bool = true) {
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: CGFloat(pointer.x), y: CGFloat(pointer.y))
    if held { glow(1, -3, 21, 21, 0x6BF2FF, 0.52) }
    let arrow = CGMutablePath()
    arrow.addLines(between: [
        p(0, 0), p(0, -20), p(5, -15), p(8.3, -22.5), p(12.4, -20.7), p(9.1, -13.5), p(16, -13.4),
    ])
    arrow.closeSubpath()
    c.setLineJoin(.round)
    c.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 2.5, color: color(0x09243F, 0.7))
    c.setLineWidth(2.5)
    c.addPath(arrow)
    c.setStrokeColor(color(0xFFFFFF))
    c.strokePath()
    c.addPath(arrow)
    c.setFillColor(color(0x0A1930))
    c.fillPath()
    if option {
        let key = CGPath(
            roundedRect: CGRect(x: 17, y: -29, width: 24, height: 19), cornerWidth: 5, cornerHeight: 5,
            transform: nil)
        c.addPath(key)
        c.setFillColor(color(held ? 0xB3F1FF : 0xFFFFFF))
        c.fillPath()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.setLineWidth(2)
        c.setLineCap(.round)
        c.setStrokeColor(color(0x13304C))
        c.beginPath()
        c.addLines(between: [p(22, -15.5), p(26, -15.5), p(31.5, -23.5), p(36, -23.5)])
        c.move(to: p(31.5, -15.5))
        c.addLine(to: p(36, -15.5))
        c.strokePath()
    }
}
func halo(_ x: Float, _ y: Float, _ radius: Float) {
    c.saveGState()
    defer { c.restoreGState() }
    let area = CGRect(
        x: CGFloat(x - radius), y: CGFloat(y - radius), width: CGFloat(2 * radius), height: CGFloat(2 * radius))
    c.setShadow(offset: .zero, blur: 3, color: color(0x275292))
    c.setLineWidth(1.7)
    c.setLineDash(phase: 0, lengths: [4, 3])
    c.setStrokeColor(color(0xB8F6FF))
    c.strokeEllipse(in: area)
    c.setFillColor(color(0x87D2FF, 0.13))
    c.fillEllipse(in: area)
}
let textures = (0...6).map { SnowPaint.flake(style: $0) }
func drawCrystal(_ f: Crystal) {
    let r = CGFloat(f.size) * (f.source != nil ? 0.56 : 0.67)
    c.saveGState()
    c.translateBy(x: CGFloat(f.p.x), y: CGFloat(f.p.y))
    c.rotate(by: CGFloat(f.rotation))
    c.setAlpha(min(1, CGFloat(f.alpha) * 1.14))
    c.draw(textures[f.style], in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
    c.restoreGState()
}
func drawSnow() {
    far.flakes.forEach { flake in
        var distant = flake
        distant.diameter *= 0.85
        distant.opacity *= 0.8
        drawCrystal(distant)
    }
    sim.flakes.forEach(drawCrystal)
    drawWindow()
    for bed in sim.snowBeds {
        if let ledge = SnowPaint.cornice(
            heights: bed.heights, visible: bed.visible, step: CGFloat(bed.columnWidth), scale: 2, seed: Int(bed.id)
        ) {
            c.draw(
                ledge,
                in: CGRect(
                    x: CGFloat(bed.origin.x), y: CGFloat(bed.origin.y) - 3, width: CGFloat(ledge.width) / 2,
                    height: CGFloat(ledge.height) / 2))
        }
    }
    sim.puffs.forEach(drawCrystal)
}
func drawBall(_ f: SnowFigure, _ t: Int) {
    let pose = (136...139).contains(t) ? t - 122 : ((140...151).contains(t) ? t - 139 : 0)
    let x = CGFloat(f.base.x)
    let y = CGFloat(f.base.y)
    let radii = f.radii.map { (CGFloat($0) * 2).rounded() * 0.5 }
    let r = radii[0]
    let art = SculptureArt.render(radii: radii, variant: f.id, scale: 2, pose: pose)
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.rotate(by: CGFloat(f.tilt))
    c.translateBy(x: 0, y: r)
    c.rotate(by: CGFloat(f.angle))
    c.draw(
        art.image,
        in: CGRect(
            x: -art.anchor.x, y: -art.anchor.y - r, width: CGFloat(art.image.width) / 2,
            height: CGFloat(art.image.height) / 2))
    c.restoreGState()
}

typealias Point = SIMD2<Float>
let pointerY: Float = 78
let start1 = Point(128, pointerY)
let end1 = Point(320, pointerY)
let start2 = Point(555, pointerY)
let roll2 = Point(441, pointerY)
let start3 = Point(58, pointerY)
let roll3 = Point(128, pointerY)
var end2 = Point(320, 139)
var end3 = Point(320, 176)
func path(_ t: Int, _ a: Int, _ b: Int, _ p: Point, _ q: Point, _ arc: Float = 0) -> Point {
    let s = max(0, min(1, Float(t - a) / Float(b - a)))
    let u = s * s * (3 - 2 * s)
    return p + (q - p) * u + Point(0, arc * sin(.pi * u))
}
func windowShift(_ t: Int) -> Point {
    if t < 163 { return path(t, 153, 163, .zero, Point(-96, 32)) }
    return path(t, 164, 176, Point(-96, 32), .zero)
}
func point(_ t: Int) -> Point {
    switch t {
    case ..<9: return path(t, 0, 8, Point(98, 103), start1)
    case ..<32: return path(t, 11, 29, start1, end1)
    case ..<47: return path(t, 32, 45, end1, start2, 69)
    case ..<65: return path(t, 48, 64, start2, roll2)
    case ..<88: return path(t, 64, 81, roll2, end2, 43)
    case ..<103: return path(t, 88, 101, end2, start3, 41)
    case ..<116: return path(t, 104, 115, start3, roll3)
    case ..<137: return path(t, 115, 132, roll3, end3, 48)
    case ..<141: return path(t, 136, 141, end3, Point(421, 158), -3)
    default: return path(t, 141, 151, Point(421, 158), Point(493, 54), 8) + windowShift(t)
    }
}

let frames = (0..<181).filter { $0 >= 135 || $0 % 6 != 5 }
let frameCount = frames.count
let file = URL(fileURLWithPath: "Assembly.gif")
let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.gif.identifier as CFString, frameCount, nil)!
CGImageDestinationSetProperties(
    dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
let resized = CGContext(
    data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
resized.interpolationQuality = .high
var now = 0.0
for t in 0..<181 {
    autoreleasepool {
        let pos = point(t)
        let dt: Double = (136...139).contains(t) ? 0.08 : ((140...151).contains(t) ? 0.075 : 0.05)
        now += dt
        sim.wind = 0.43 + 0.35 * sin(Float(now) * 1.12)
        far.wind = sim.wind * 0.85
        let delta = windowShift(t)
        window = WindowSurface(
            id: 45, frame: CGRect(x: 20 + CGFloat(delta.x), y: -40 + CGFloat(delta.y), width: 600, height: 114))
        sim.updateWindows([window], interval: Float(dt))
        if [10, 47, 103].contains(t) {
            let ok = craft.begin(pos, time: now)
            precondition(ok)
        } else if craft.held != nil {
            craft.drag(pos, time: now)
        }
        if t == 64 {
            let f = craft.figures[0]
            end2 = Point(f.base.x, f.base.y + f.height + craft.held!.radius * 0.51)
        }
        if t == 115 {
            let f = craft.figures[0]
            end3 = Point(f.base.x, f.base.y + f.height + craft.held!.radius * 0.66)
        }
        if [30, 85, 136].contains(t) {
            craft.end(time: now)
            precondition(craft.figures.count == 1)
        }
        sim.shaping = true
        let steps = Int(ceil(60 * dt))
        let step = Float(dt) / Float(steps)
        for _ in 0..<steps {
            sim.step(dt: step, cursor: pos)
            far.step(dt: step, cursor: pos)
            craft.step(step)
        }
        guard frames.contains(t) else { return }
        c.draw(backdrop, in: CGRect(x: 0, y: 0, width: w, height: h))
        drawSnow()
        if t < 31 {
            caption("Зажми ⌥ и веди по сугробу")
        } else if t < 86 {
            caption("Поставь второй снежок на первый")
        } else if t < 136 {
            caption("Добавь сверху третий снежок")
        } else if t < 152 {
            caption("Снеговик готов!")
        } else {
            caption("Сдвинь окно")
        }
        for f in craft.figures where f !== craft.held { drawBall(f, t) }
        if let f = craft.target {
            halo(f.base.x, f.base.y + f.height, f.radii.last! + 6)
        } else if craft.held == nil && craft.canStart(pos) && t < 136 {
            halo(pos.x, pos.y, 11)
        }
        if let f = craft.held { drawBall(f, t) }
        drawCursor(pos, craft.held != nil || (153...176).contains(t), t < 136)
        resized.draw(c.makeImage()!, in: CGRect(x: 0, y: 0, width: w, height: h))
        let delay = dt == 0.075 ? (t % 2 == 0 ? 0.07 : 0.08) : dt
        CGImageDestinationAddImage(
            dest, resized.makeImage()!,
            [
                kCGImagePropertyGIFDictionary: [
                    kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay,
                ]
            ] as CFDictionary)
    }
}
precondition(craft.figures.count == 1 && craft.figures[0].isSnowman)
precondition(CGImageDestinationFinalize(dest))
let src = CGImageSourceCreateWithURL(file as CFURL, nil)!
print("Frames", CGImageSourceGetCount(src), "bytes", try Data(contentsOf: file).count)
