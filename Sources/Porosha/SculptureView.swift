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

        func layout(_ f: SnowFigure, scale: CGFloat, lifted: Bool, cursor: XY, calm: Bool, snap: XY?) {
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
            let base = snap ?? f.base
            let point = CGPoint(x: CGFloat(base.x), y: CGFloat(base.y) + pivot * (1 - squash))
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
    private var hover: XY?
    private var pending: (point: XY, time: TimeInterval)?
    private var sampledDrag = false
    private var lastEvent: TimeInterval = 0
    private var blocked = false
    var isTracking: Bool { pending != nil || workshop.held != nil }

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

    private func canGrab(_ p: XY, flags: NSEvent.ModifierFlags) -> Bool {
        guard !blocked, flags.intersection([.command, .control]).isEmpty,
              p.x >= 0, p.x < workshop.simulation.width,
              p.y >= 0, p.y < workshop.simulation.height else { return false }
        if flags.contains(.option) { return workshop.canStart(p) }
        return workshop.hit(p) != nil || workshop.canRoll(at: p)
    }

    private func local(_ event: NSEvent) -> XY {
        let p = convert(event.locationInWindow, from: nil)
        return XY(Float(p.x), Float(p.y))
    }

    private func capture(_ active: Bool) {
        guard let window, window.ignoresMouseEvents == active else { return }
        window.ignoresMouseEvents = !active
    }

    private func press(_ point: XY, time: TimeInterval, sampled: Bool) {
        // Don't scoop snow or move a figure on a single click.
        pending = (point, time)
        sampledDrag = sampled
        hover = nil
        lastEvent = time
        workshop.simulation.shaping = true
        capture(true)
    }

    private func move(_ point: XY, time: TimeInterval) {
        if let start = pending {
            let delta = point - start.point
            guard delta.x * delta.x + delta.y * delta.y >= 4 else { return }
            pending = nil
            guard workshop.begin(start.point, time: start.time) else {
                stop()
                return
            }
        }
        workshop.drag(point, time: time)
    }

    private func release(_ point: XY, time: TimeInterval, toss: Bool) {
        if isTracking {
            move(point, time: time)
            workshop.end(time: time, toss: toss)
        }
        pending = nil
        sampledDrag = false
        hover = nil
        workshop.simulation.shaping = false
        capture(false)
    }

    override func mouseDown(with event: NSEvent) {
        let p = local(event)
        guard !isTracking, canGrab(p, flags: event.modifierFlags) else { return }
        press(p, time: event.timestamp, sampled: false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        lastEvent = event.timestamp
        sampledDrag = false
        move(local(event), time: event.timestamp)
    }

    override func mouseUp(with event: NSEvent) {
        release(local(event), time: event.timestamp, toss: true)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard event.modifierFlags.contains(.option), !isTracking,
              let f = workshop.hit(local(event)) else { return }
        workshop.breakApart(f)
        hover = nil
        capture(false)
    }

    func stop() {
        pending = nil
        hover = nil
        sampledDrag = false
        workshop.cancel()
        capture(false)
        halo.isHidden = true
    }

    /// Only arm the panel over snow or a figure. A drag that started in a
    /// different app must be able to cross a drift without being captured.
    func prepare(cursor: XY, flags: NSEvent.ModifierFlags = NSEvent.modifierFlags,
                 buttons: Int = NSEvent.pressedMouseButtons,
                 time: TimeInterval = CACurrentMediaTime(), blocked: Bool = false) {
        self.blocked = blocked
        let primaryDown = buttons & 1 != 0
        let eligible = canGrab(cursor, flags: flags)
        if !isTracking, buttons == 1, let previous = hover, eligible,
           window?.ignoresMouseEvents == false {
            // Transparent pixels and the first click outside the menu can
            // consume mouseDown. Only recover an already highlighted grab.
            let delta = cursor - previous
            if delta.x * delta.x + delta.y * delta.y <= 24 * 24 {
                press(cursor, time: time, sampled: true)
            }
        }
        if isTracking && (sampledDrag || time - lastEvent > 0.08) {
            if primaryDown { move(cursor, time: time) }
            else { release(cursor, time: time, toss: sampledDrag) }
        }
        hover = !isTracking && buttons == 0 && eligible ? cursor : nil
        capture(isTracking || hover != nil)
        // Approaching a drift should leave enough snow to start rolling.
        workshop.simulation.shaping = isTracking || hover != nil
    }

    func present(_ dt: Float, cursor: XY) {
        workshop.step(dt)
        let canPack = hover != nil || pending != nil
        if workshop.figures.isEmpty && stamps.isEmpty && !canPack && halo.isHidden { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let scale = window?.backingScaleFactor ?? 2
        let ids = Set(workshop.figures.map(\.id))
        for id in stamps.keys where !ids.contains(id) {
            stamps.removeValue(forKey: id)?.layer.removeFromSuperlayer()
        }
        let snap = workshop.snapPreview
        for f in workshop.figures {
            let stamp = stamps[f.id] ?? Stamp()
            if stamp.layer.superlayer == nil {
                stamps[f.id] = stamp
                scene.addSublayer(stamp.layer)
            }
            let lifted = f === workshop.held
            stamp.layout(f, scale: scale, lifted: lifted, cursor: cursor,
                         calm: workshop.simulation.reduceMotion, snap: lifted ? snap : nil)
        }
        if let snap, let f = workshop.held {
            mark(x: snap.x, y: snap.y + f.radius, radius: f.radius + 4, joining: true)
        } else if let p = pending?.point ?? hover {
            if let f = workshop.hit(p) {
                let centers = f.centers
                let nearest = centers.indices.min { abs(f.base.y + centers[$0] - p.y) < abs(f.base.y + centers[$1] - p.y) }!
                mark(x: f.base.x, y: f.base.y + centers[nearest], radius: f.radii[nearest] + 4)
            } else {
                let y = max(10, min(workshop.simulation.height - 10, p.y))
                mark(x: p.x, y: y, radius: 9)
            }
        } else { halo.isHidden = true }
    }

    private func mark(x: Float, y: Float, radius: Float, joining: Bool = false) {
        halo.zPosition = joining ? 5 : 3
        halo.fillColor = joining ? nil : CGColor(srgbRed: 0.35, green: 0.8, blue: 1, alpha: 0.16)
        halo.lineWidth = joining ? 2.25 : 1.75
        let r = CGFloat(radius)
        halo.isHidden = false
        halo.contentsScale = window?.backingScaleFactor ?? 2
        halo.bounds = CGRect(x: 0, y: 0, width: 2*r, height: 2*r)
        halo.position = CGPoint(x: CGFloat(x), y: CGFloat(y))
        halo.path = CGPath(ellipseIn: halo.bounds, transform: nil)
    }
}
