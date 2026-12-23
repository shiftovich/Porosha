import CoreGraphics
import Foundation

enum WeatherTests {
    static func run() {
        profile()
        accumulation()
        depthAndReset()
        shedding()
        cursor()
        modesAndWind()
        limitsAndStability()
        artwork()
    }

    private static func advance(_ sim: SnowSimulation, frames: Int) {
        for _ in 0..<frames { sim.step(dt: 1/30, cursor: XY(-200, -200)) }
    }

    private static func profile() {
        let bed = SnowLayer(1, at: XY(-3, 50), span: 29, depth: 12)
        precondition(bed.count == 10 && bed.index(at: -4) == nil && bed.index(at: 27) == nil)
        for i in bed.heights.indices { precondition(bed.index(at: bed.centerX(i)) == i) }
        bed.set(4, 99)
        bed.set(5, -1)
        bed.refreshTop()
        precondition(bed.top == 12 && bed.surface(4) == 62 && bed.heights[5] == 0)
        bed.soften(dt: 1, melts: false)
        precondition(bed.top < 12 && abs(bed.heights.reduce(0, +) - 12) < 0.001)
        let before = bed.heights
        bed.fit(39)
        precondition(bed.heights == before + [0, 0, 0])
        bed.fit(30)
        precondition(bed.heights == before)

        let blocker = CGRect(x: 9, y: 40, width: 3, height: 20)
        bed.mask([blocker], screenWidth: 24)
        precondition(bed.visible == [false, true, true, true, false, true, true, true, true, false])
        let revision = bed.revision
        bed.mask([blocker], screenWidth: 24)
        precondition(bed.revision == revision)
        bed.dust(4, volume: 100)
        precondition(bed.heights[4] == before[4] && bed.heights[5] > before[5])
        bed.mask([blocker.offsetBy(dx: 0, dy: 20)], screenWidth: 24)
        precondition(bed.visible[4] && bed.heights[4] == before[4])
        let packed = bed.heights.reduce(0, +)
        bed.soften(dt: 1, melts: true)
        precondition(bed.top == bed.heights.max() && bed.heights.reduce(0, +) < packed)
    }

    private static func accumulation() {
        let sim = SnowSimulation(width: 480, height: 240, snowfall: .heavy, seed: 37)
        sim.thaws = false
        var window = WindowSurface(id: 17, frame: CGRect(x: 0, y: 0, width: 480, height: 125))
        window.blockers = [CGRect(x: 150, y: 0, width: 180, height: 160)]
        let outside = WindowSurface(id: 18, frame: window.frame.offsetBy(dx: -500, dy: 0))
        sim.updateWindows([outside, window, window], interval: 0)
        precondition(sim.snowBeds.map(\.id) == [0, 17] && !sim.hasSnow)
        let bed = sim.snowBeds[1]
        let hidden = bed.heights.indices.filter { !bed.visible[$0] }
        precondition(!hidden.isEmpty)
        advance(sim, frames: 300)
        precondition(bed.top > 0 && sim.pileTop > 0 && hidden.allSatisfy { bed.heights[$0] == 0 })
        let before = bed.heights
        window.blockers = []
        sim.updateWindows([window], interval: 0.1)
        precondition(sim.snowBeds[1] === bed && bed.heights == before && sim.puffs.isEmpty)
        advance(sim, frames: 240)
        precondition(hidden.contains { bed.heights[$0] > 0 })

        sim.clear()
        precondition(!sim.hasSnow && sim.spriteCount == 0)
        advance(sim, frames: 10)
        precondition(sim.spriteCount == 0)
        advance(sim, frames: 20)
        precondition(!sim.flakes.isEmpty)
    }

    private static func depthAndReset() {
        let sim = SnowSimulation(width: 700, height: 500, snowfall: .steady, seed: 815)
        let window = WindowSurface(id: 3, frame: CGRect(x: 125, y: 0, width: 450, height: 250))
        sim.primingSnow()
        sim.updateWindows([window], interval: 0.1)
        precondition(sim.snowBeds[1].top > 1)
        sim.windowDepth = 1
        sim.updateWindows([window], interval: 0.1)
        let bed = sim.snowBeds[1]
        precondition(bed.limit == 1 && bed.top == 1 && bed.heights.allSatisfy { $0 <= 1 })
        sim.clear()
        sim.resetWindows()
        sim.updateWindows([window], interval: 0.1)
        precondition(!sim.hasSnow && sim.snowBeds[1].top == 0)
    }

    private static func shedding() {
        // Identical travel at two speeds isolates the impulse of the window.
        func slide(interval: Float) -> Float {
            let sim = SnowSimulation(width: 720, height: 400, snowfall: .off, seed: 10)
            let upper = WindowSurface(id: 2, frame: CGRect(x: 100, y: 60, width: 420, height: 240))
            let lower = WindowSurface(id: 1, frame: CGRect(x: 0, y: 20, width: 720, height: 80))
            sim.updateWindows([lower, upper], interval: 0.1)
            let bed = sim.snowBeds[2]
            for i in bed.heights.indices { bed.set(i, 8) }
            bed.refreshTop()
            sim.updateWindows([lower, upper.shifted(by: 60)], interval: interval)
            let remaining = bed.heights.reduce(0, +)
            precondition(remaining > 0 && remaining < 8 * Float(bed.count))
            precondition(!sim.puffs.isEmpty && sim.puffs.allSatisfy { $0.source == upper.id })
            sim.updateWindows([lower], interval: 0.1)
            precondition(bed.top == 0 && sim.snowBeds.count == 2)
            advance(sim, frames: 150)
            precondition(sim.snowBeds[1].top > 0 && sim.spriteCount == 0)
            sim.resetWindows()
            precondition(sim.snowBeds.map(\.id) == [0])
            return remaining
        }
        precondition(slide(interval: 0.03) < slide(interval: 0.2))
    }

    private static func cursor() {
        let sim = SnowSimulation(width: 480, height: 240, snowfall: .off, seed: 11)
        let floor = sim.snowBeds[0]
        for i in floor.heights.indices { floor.set(i, 10) }
        floor.refreshTop()
        sim.shaping = true
        sim.step(dt: 1/60, cursor: XY(10, 4))
        sim.step(dt: 1/60, cursor: XY(30, 4))
        sim.shaping = false
        sim.reduceMotion = true
        sim.step(dt: 1/60, cursor: XY(50, 4))
        precondition(sim.puffs.isEmpty && floor.heights.allSatisfy { $0 == 10 })
        sim.reduceMotion = false
        sim.step(dt: 1/60, cursor: XY(70, 4))
        precondition(sim.puffs.isEmpty && floor.heights.allSatisfy { $0 == 10 })

        // Moving the pointer still pushes flakes in the air.
        let windy = SnowSimulation(width: 480, height: 240, snowfall: .steady, seed: 43)
        let quiet = SnowSimulation(width: 480, height: 240, snowfall: .steady, seed: 43)
        windy.primingSnow()
        quiet.primingSnow()
        let p = windy.flakes.first { $0.p.y > 60 }!.p
        for field in [windy, quiet] { field.step(dt: 1/60, cursor: p - XY(14, 0)) }
        windy.step(dt: 1/60, cursor: p)
        quiet.step(dt: 1/60, cursor: p - XY(14, 0))
        precondition(zip(windy.flakes, quiet.flakes).contains { $0.v.x > $1.v.x + 1 })
    }

    private static func modesAndWind() {
        func start(_ mode: Snowfall, lowPower: Bool = false, reduced: Bool = false) -> SnowSimulation {
            let sim = SnowSimulation(width: 1200, height: 800, snowfall: mode, seed: 908)
            sim.lowPower = lowPower
            sim.reduceMotion = reduced
            sim.primingSnow()
            let count = sim.spriteCount
            sim.primingSnow()
            precondition(sim.spriteCount == count)
            return sim
        }
        let paused = start(.off)
        precondition(!paused.hasSnow && paused.spriteCount == 0)
        paused.sparkle(at: .zero, count: -1)
        paused.reduceMotion = true
        paused.sparkle(at: .zero, count: 0)
        precondition(paused.puffs.isEmpty)
        paused.sparkle(at: .zero, count: 1)
        precondition(paused.puffs.count == 1)
        paused.sparkle(at: .zero, count: 50)
        precondition(paused.puffs.count == 4)
        let left = start(.steady), right = start(.steady)
        precondition(start(.light).spriteCount < left.spriteCount && start(.heavy).spriteCount > left.spriteCount)
        precondition(start(.steady, lowPower: true).spriteCount < left.spriteCount)
        precondition(start(.steady, reduced: true).spriteCount < left.spriteCount)
        let changing = start(.variable)
        let initial = changing.spriteCount
        advance(changing, frames: 120)
        precondition(changing.spriteCount != initial)
        precondition(left.flakes.map(\.p) == right.flakes.map(\.p))
        left.wind = -1
        right.wind = 1
        advance(left, frames: 30)
        advance(right, frames: 30)
        precondition(left.flakes.reduce(0) { $0 + $1.v.x } < 0)
        precondition(right.flakes.reduce(0) { $0 + $1.v.x } > 0)
        right.snowfall = .off
        advance(right, frames: 60)
        precondition(right.spriteCount == 0 && right.hasSnow)
    }

    private static func limitsAndStability() {
        let sim = SnowSimulation(width: 3840, height: 2160, snowfall: .heavy, seed: 97)
        sim.primingSnow()
        precondition(sim.flakes.count == 900)
        let point = XY(500, 340)
        sim.sparkle(at: point, count: 200)
        precondition(sim.puffs.count == 50 && sim.puffs.contains { $0.style == 6 })
        for _ in 0..<20 { sim.crumble(at: point, radius: 50) }
        precondition(sim.puffs.count == 720)
        let intervals: [Float] = [1/120, 0, 1/30, 1/60, 1, -1]
        for frame in 0..<1200 {
            sim.wind = sin(Float(frame) * 0.03)
            sim.step(dt: intervals[frame % intervals.count], cursor: XY(Float(frame), 4))
            if frame % 60 != 0 { continue }
            precondition(sim.flakes.count <= 900 && sim.puffs.count <= 720)
            for c in sim.flakes + sim.puffs {
                precondition(c.p.x.isFinite && c.p.y.isFinite && c.rotation.isFinite)
                precondition(c.size > 0 && (0...1).contains(c.alpha) && (0...6).contains(c.style))
            }
            for bed in sim.snowBeds {
                precondition(bed.top == bed.heights.max() && bed.heights.allSatisfy { (0...bed.limit).contains($0) })
            }
        }
    }

    private static func artwork() {
        var textures = Set<Data>()
        for style in 0...6 {
            let image = SnowPaint.flake(style: style)
            let bytes = image.dataProvider!.data! as Data
            precondition(image.width == 80 && image.height == 80 && image.bitsPerPixel == 32)
            precondition(bytes[3] == 0 && bytes[40 * image.bytesPerRow + 40 * 4 + 3] > 200)
            textures.insert(bytes)
        }
        precondition(textures.count == 7)
        func bank(_ heights: [Float], scale: CGFloat = 1) -> CGImage? {
            SnowPaint.cornice(heights: heights, visible: [true, false, true], step: 3, scale: scale, seed: 41)
        }
        precondition(bank([]) == nil && bank([0, 9, 0]) == nil)
        for scale in 1...3 {
            let image = bank([12, 12, 12], scale: CGFloat(scale))!
            precondition(image.width == 9 * scale && image.height == 40 * scale)
            let bytes = image.dataProvider!.data! as Data
            for y in 0..<image.height {
                for x in (3 * scale)..<(6 * scale) { precondition(bytes[y * image.bytesPerRow + 4 * x + 3] == 0) }
            }
            let center = 4 * (3 * scale / 2) + 3
            precondition(bytes[center] == 0 && bytes[35 * scale * image.bytesPerRow + center] == 255)
        }
    }
}
