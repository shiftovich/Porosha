import CoreGraphics
import Foundation

/// Synthetic window motion in the same lower-left coordinate system as the renderer.
/// Fixed profiles avoid relying on any particular randomly generated flake.
enum DriftTests {
    private static let idle = SIMD2<Float>(-10_000, -10_000)

    private static func shelf(
        _ id: CGWindowID = 1, x: CGFloat = 100, top: CGFloat = 280, width: CGFloat = 400,
        blockers: [CGRect] = [], dock: Bool = false
    ) -> WindowSurface {
        WindowSurface(id: id, frame: CGRect(x: x, y: top - 80, width: width, height: 80),
                      blockers: blockers, cornerRadius: 16, cornerExponent: 2.5, isDock: dock)
    }

    private static func scene(_ windows: [WindowSurface] = []) -> SnowSimulation {
        let simulation = SnowSimulation(width: 720, height: 400, snowfall: .off)
        simulation.thaws = false
        simulation.updateWindows(windows, interval: 0.1)
        for layer in simulation.snowBeds {
            for i in 0..<layer.count { layer.set(i, 0) }
            layer.refreshTop()
        }
        return simulation
    }

    private static func fill(_ layer: SnowLayer) {
        for i in (layer.count / 4)..<(layer.count * 3 / 4) { layer.set(i, 8) }
        layer.refreshTop()
    }

    private static func advance(_ s: SnowSimulation, frames: Int = 1) {
        for _ in 0..<frames { _ = s.step(dt: 1.0 / 60, cursor: idle) }
    }

    private static func deposition() {
        let layer = SnowLayer(origin: .zero, columns: 150, columnWidth: 2, depth: 14,
                              opensAtEdges: false, phases: (0, 0))
        let remainder = layer.deposit(160, at: 0, wide: true)
        precondition(remainder > 0 && remainder < 160)
        layer.refreshTop()
        let peak = layer.top
        for _ in 0..<60 { _ = layer.relax(repose: 0.8, rounding: 0.15) }
        layer.refreshTop()
        precondition(layer.top < peak)
        precondition(abs(layer.heights.reduce(0,+) * layer.columnWidth + remainder - 160) < 0.01)
        let settled = layer.top
        _ = layer.thaw(dt: 1, down: 0, rate: 0.2, settle: 8)
        layer.refreshTop()
        precondition(layer.top < settled && layer.heights.allSatisfy { $0 >= 0 && $0.isFinite })
    }

    private static func snowfall() {
        let s = scene([shelf(x: 60, width: 600)])
        s.snowfall = .heavy
        advance(s, frames: 60 * 18)
        precondition(s.spriteCount > 0 && s.hasSnow)
        precondition(s.snowBeds[1].top > 0.5, "Flakes did not settle on the window")
    }

    private static func movement() {
        let s = scene([shelf()])
        let ledge = s.snowBeds[1]
        fill(ledge)
        let mass = ledge.heights.reduce(0,+)
        s.updateWindows([shelf(x: 101)], interval: 0.2)
        advance(s)
        precondition(ledge.origin.x == 101 && abs(ledge.heights.reduce(0,+) - mass) < 0.01)
        s.updateWindows([shelf(x: 450, top: 200)], interval: 1.0 / 120)
        advance(s)
        precondition(ledge.top < 0.1 && s.spriteCount > 0, "A fast window jump must shed its snow")
    }

    private static func closing() {
        let s = scene([shelf()])
        fill(s.snowBeds[1])
        s.updateWindows([], interval: 0.05)
        precondition(s.snowBeds.count == 1 && s.spriteCount > 0)
        advance(s, frames: 120)
        precondition(s.pileTop > 0, "Snow from a closed window did not reach the ground")
    }

    private static func occlusion() {
        let front = shelf(2, x: 60, top: 320, width: 240)
        let back = shelf(blockers: [front.frame])
        let s = scene([front, back])
        let ledge = s.snowBeds.first { $0.origin.y == 280 }!
        precondition(!ledge.visible[ledge.clampedIndex(at: 150)])
        precondition(ledge.visible[ledge.clampedIndex(at: 450)])
        fill(ledge)
        s.updateWindows([shelf()], interval: 0.05)
        precondition(ledge.visible.allSatisfy { $0 } && ledge.top > 0)
        precondition(ledge.bed[0] < 0 && ledge.bed[ledge.count / 2] == 0)
    }

    private static func spaceSwitch() {
        let s = scene([shelf()])
        fill(s.snowBeds[1])
        s.updateWindows([], interval: 0.1, elsewhere: [1])
        advance(s, frames: 20)
        precondition(!s.hasSnow && s.spriteCount == 0)
        s.updateWindows([shelf(x: 180)], interval: 0.1)
        advance(s)
        precondition(s.snowBeds[1].top > 0 && s.snowBeds[1].origin.x == 180)
    }

    private static func cleanup() {
        for calm in [true, false] {
            let s = scene([shelf(), shelf(2, top: 90, dock: true)])
            s.snowBeds.forEach(fill)
            s.updateWindows([shelf()], interval: 0.1, elsewhere: [2])
            s.blowAway(direction: calm ? 1 : -1, calm: calm)
            advance(s, frames: 240)
            s.updateWindows([shelf(), shelf(2, top: 90, dock: true)], interval: 0.1)
            advance(s)
            precondition(!s.hasSnow && s.spriteCount == 0, "Cleared snow must not reappear on a Space switch")
        }
    }

    private static func resizeAndUpload() {
        let s = scene([shelf(dock: true)])
        fill(s.snowBeds[1])
        s.resize(width: 900, height: 550)
        s.updateWindows([shelf(width: 520, dock: true)], interval: 0.1)
        advance(s)
        let count = s.columnCount
        var buffer = [Float](repeating: .nan, count: count)
        let piles = buffer.withUnsafeMutableBufferPointer { s.writeLayers(into: $0.baseAddress!, capacity: count) }
        precondition(piles.count == 1 && piles[0].isDock && piles[0].count == 260)
        let pile = piles[0]
        for i in 0..<pile.count {
            let base = buffer[pile.offset + pile.count + i]
            let level = buffer[pile.offset + i]
            precondition(base.isFinite && level.isFinite && level >= base)
        }
        let limited = buffer.withUnsafeMutableBufferPointer { s.writeLayers(into: $0.baseAddress!, capacity: 1) }
        precondition(limited.isEmpty)
    }

    static func run() {
        deposition()
        snowfall()
        movement()
        closing()
        occlusion()
        spaceSwitch()
        cleanup()
        resizeAndUpload()
        print("8 проверок снега и окон пройдены.")
    }
}
