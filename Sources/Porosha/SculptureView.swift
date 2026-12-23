import AppKit

/// A transparent layer above the falling snow. Static figures reuse their textures.
final class SculptureView: NSView {
    private final class Stamp {
        let layer = CALayer()
        var radii: [CGFloat] = []
        var scale: CGFloat = 0
        var anchor: CGPoint = .zero

        private var pose = -1
        private var waveStart: Float = -10
        private var nearby = false

        private func expression(_ f: SnowFigure, cursor: XY, calm: Bool) -> Int {
            guard f.isSnowman && !calm else { return 0 }
            let head = f.base + XY(0, f.centers[2])
            let d = cursor - head
            let range: Float = nearby ? 108 : 78
            let close = d.x*d.x + d.y*d.y < range*range
            if close && !nearby && f.stackAge > 1.5 && f.age - waveStart > 3 {
                waveStart = f.age
            }
            nearby = close
            if f.stackAge < 0.32 { return 14 + min(3, Int(f.stackAge / 0.08)) }
            let t = min(f.stackAge - 0.32, f.age - waveStart)
            if t < 0.9 { return 1 + min(11, Int(t / 0.075)) }
            let blink = (f.age + Float(f.id) * 0.71).truncatingRemainder(dividingBy: 4.3)
            return blink < 0.12 ? 13 : 0
        }

        func layout(_ f: SnowFigure, scale: CGFloat, lifted: Bool, cursor: XY, calm: Bool) {
            layer.isHidden = f.hidden
            guard !f.hidden else { return }
            let radii = f.radii.map { (CGFloat($0) * 2).rounded() * 0.5 }
            let expression = expression(f, cursor: cursor, calm: calm)
            let single = radii.count == 1
            let pivot = single ? radii[0] : 0
            if self.radii != radii || self.scale != scale || pose != expression {
                let art = SculptureArt.render(radii: radii, variant: f.id, scale: scale, pose: expression)
                pose = expression
                self.radii = radii
                self.scale = scale
                layer.contents = art.image
                anchor = art.anchor
                let size = CGSize(width: CGFloat(art.image.width) / scale, height: CGFloat(art.image.height) / scale)
                layer.bounds = CGRect(origin: .zero, size: size)
                layer.anchorPoint = CGPoint(x: anchor.x / size.width, y: (anchor.y + pivot) / size.height)
                layer.contentsScale = scale
            }
            var squash: CGFloat = 0
            if !calm && !lifted {
                if f.landingAge < 0.32 {
                    squash += CGFloat(0.14 * f.landingStrength * sin(f.landingAge * 32) * exp(-f.landingAge * 10))
                }
                if f.stackAge < 0.34 {
                    squash += CGFloat(0.09 * cos(f.stackAge * 24) * exp(-f.stackAge * 9))
                }
            }
            let point = CGPoint(x: CGFloat(f.base.x), y: CGFloat(f.base.y) + pivot * (1 - squash))
            if layer.position != point { layer.position = point }
            layer.zPosition = lifted ? 4 : 1
            let rotation = calm ? 0 : CGFloat(single ? f.angle : f.tilt)
            layer.setAffineTransform(CGAffineTransform(scaleX: 1 + squash * 0.58, y: 1 - squash).rotated(by: rotation))
        }
    }

    let workshop: SnowWorkshop
    private let scene = CALayer()
    private let halo = CAShapeLayer()
    private var stamps: [Int: Stamp] = [:]
    private var lastButtonDown: Double = 0
    private var optionDown = false

    init(frame: CGRect, workshop: SnowWorkshop) {
        self.workshop = workshop
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
        scene.frame = bounds
        scene.isOpaque = false
        layer = scene
        wantsLayer = true
        halo.isHidden = true
        halo.zPosition = 3
        halo.strokeColor = CGColor(srgbRed: 0.82, green: 0.96, blue: 1, alpha: 1)
        halo.fillColor = CGColor(srgbRed: 0.35, green: 0.8, blue: 1, alpha: 0.16)
        halo.lineWidth = 1.75
        halo.lineDashPattern = [4,3]
        halo.shadowColor = CGColor(srgbRed: 0.12, green: 0.32, blue: 0.54, alpha: 1)
        halo.shadowRadius = 2
        halo.shadowOpacity = 0.9
        halo.shadowOffset = .zero
        scene.addSublayer(halo)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }

    static func wantsSculpting(_ flags: NSEvent.ModifierFlags) -> Bool {
        flags.intersection([.command, .option, .control]) == .option
    }

    private func local(_ event: NSEvent) -> SIMD2<Float> {
        let p = convert(event.locationInWindow, from: nil)
        return SIMD2(Float(p.x),Float(p.y))
    }

    override func mouseDown(with event: NSEvent) {
        guard Self.wantsSculpting(event.modifierFlags) else { return }
        if workshop.begin(local(event), time: event.timestamp) {
            lastButtonDown = CACurrentMediaTime()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        workshop.drag(local(event), time: event.timestamp)
    }

    override func mouseUp(with event: NSEvent) {
        workshop.drag(local(event), time: event.timestamp)
        workshop.end(time: event.timestamp)
        window?.ignoresMouseEvents = true
    }

    override func rightMouseDown(with event: NSEvent) {
        guard Self.wantsSculpting(event.modifierFlags), let f = workshop.hit(local(event)) else { return }
        workshop.breakApart(f)
        window?.ignoresMouseEvents = true
    }

    func stop() {
        workshop.cancel()
        window?.ignoresMouseEvents = true
        halo.isHidden = true
    }

    func prepare() {
        optionDown = Self.wantsSculpting(NSEvent.modifierFlags)
        // In case a system gesture, Space switch or sleep consumed the mouse-up.
        if workshop.held != nil && NSEvent.pressedMouseButtons & 1 == 0 && CACurrentMediaTime() - lastButtonDown > 0.12 {
            workshop.end(time: 0, toss: false)
        }
        workshop.simulation.shaping = workshop.held != nil || optionDown
    }

    func present(_ dt: Float, cursor: SIMD2<Float>) {
        workshop.step(dt)
        let canPack = optionDown && workshop.canStart(cursor)
        let handles = workshop.held != nil || (canPack && NSEvent.pressedMouseButtons == 0)
        if let window, window.ignoresMouseEvents == handles { window.ignoresMouseEvents = !handles }
        if workshop.figures.isEmpty && stamps.isEmpty && !canPack && halo.isHidden { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let scale = window?.backingScaleFactor ?? 2
        let ids = Set(workshop.figures.map(\.id))
        for id in stamps.keys where !ids.contains(id) {
            stamps.removeValue(forKey: id)?.layer.removeFromSuperlayer()
        }
        for f in workshop.figures {
            let stamp = stamps[f.id] ?? Stamp()
            if stamp.layer.superlayer == nil {
                stamps[f.id] = stamp
                scene.addSublayer(stamp.layer)
            }
            stamp.layout(f, scale: scale, lifted: f === workshop.held, cursor: cursor, calm: workshop.simulation.reduceMotion)
        }
        if let target = workshop.target {
            mark(x: target.base.x, y: target.base.y + target.height, radius: target.radii.last! + 6)
        } else if canPack && workshop.held == nil {
            if let f = workshop.hit(cursor) { mark(x: f.base.x, y: f.base.y + f.radius, radius: f.radius + 5) }
            else { mark(x: cursor.x, y: cursor.y, radius: 10) }
        } else { halo.isHidden = true }
    }

    private func mark(x: Float, y: Float, radius: Float) {
        let r = CGFloat(radius)
        halo.isHidden = false
        halo.contentsScale = window?.backingScaleFactor ?? 2
        halo.bounds = CGRect(x: 0, y: 0, width: 2*r, height: 2*r)
        halo.position = CGPoint(x: CGFloat(x), y: CGFloat(y))
        halo.path = CGPath(ellipseIn: halo.bounds, transform: nil)
    }
}
