import AppKit

/// One transparent tree per display. Flakes share seven small images.
final class SnowScene {
    let root = CALayer()
    private let scale: CGFloat
    private let bank = CALayer()
    private let sky = CALayer()
    private var strips: [UInt32: Strip] = [:]
    private var sprites: [Sprite] = []
    private var shown = 0

    private final class Strip {
        let layer = CALayer()
        weak var bed: SnowLayer?
        var revision = -1
        var lastDraw = -Double.infinity
        func update(_ snow: SnowLayer, scale: CGFloat, now: Double, shaping: Bool) {
            let frame = CGRect(x: CGFloat(snow.origin.x), y: CGFloat(snow.origin.y) - 3,
                               width: CGFloat(snow.width), height: 40)
            let moved = layer.frame != frame
            if moved { layer.frame = frame }
            let newBed = bed !== snow
            guard newBed || revision != snow.revision else { return }
            guard newBed || moved || shaping || snow.top == 0 || now - lastDraw >= 0.08 else { return }
            bed = snow
            revision = snow.revision
            lastDraw = now
            layer.contentsScale = scale
            if snow.top == 0 || !snow.visible.contains(true) {
                layer.contents = nil
            } else {
                layer.contents = SnowPaint.cornice(heights: snow.heights, visible: snow.visible,
                    step: CGFloat(snow.columnWidth), scale: scale, seed: Int(snow.id))
            }
        }
    }

    private final class Sprite {
        let layer = CALayer()
        private var style = -1
        private var side: CGFloat = 0
        func place(_ grain: Crystal) {
            if style != grain.style {
                style = grain.style
                layer.contents = SnowPaint.flake(style: style)
                if style == 3 || style == 4 { layer.setAffineTransform(.identity) }
            }
            let size = CGFloat(grain.size)
            if abs(size - side) > 0.05 {
                side = size
                layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            }
            layer.position = CGPoint(x: CGFloat(grain.p.x), y: CGFloat(grain.p.y))
            layer.opacity = grain.alpha
            if style < 3 || style >= 5 {
                layer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(grain.rotation)))
            }
        }
    }

    init(size: CGSize, scale: CGFloat) {
        self.scale = scale
        root.frame = CGRect(origin: .zero, size: size)
        root.contentsScale = scale
        root.masksToBounds = true
        for layer in [bank, sky] {
            layer.frame = root.bounds
            root.addSublayer(layer)
        }
    }

    func display(_ sim: SnowSimulation) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let now = CACurrentMediaTime()
        let ids = Set(sim.snowBeds.map(\.id))
        for id in strips.keys where !ids.contains(id) {
            strips.removeValue(forKey: id)?.layer.removeFromSuperlayer()
        }
        for snow in sim.snowBeds.reversed() {
            let strip = strips[snow.id] ?? Strip()
            if strip.layer.superlayer == nil {
                bank.addSublayer(strip.layer)
                strips[snow.id] = strip
            }
            strip.update(snow, scale: scale, now: now, shaping: sim.shaping)
        }
        while sprites.count < sim.spriteCount {
            let sprite = Sprite()
            sky.addSublayer(sprite.layer)
            sprites.append(sprite)
        }
        var index = 0
        for batch in [sim.flakes, sim.puffs] {
            for grain in batch {
                if index >= shown { sprites[index].layer.isHidden = false }
                sprites[index].place(grain)
                index += 1
            }
        }
        while shown > index {
            shown -= 1
            sprites[shown].layer.isHidden = true
        }
        shown = index
        // Trim in small batches after a large shower.
        if sprites.count > shown + 128 {
            for _ in 0..<24 { sprites.removeLast().layer.removeFromSuperlayer() }
        }
    }
}
