import CoreGraphics
import Foundation

/// Replay pointer paths at fixed times, independent of AppKit and the desktop.
enum WorkshopTests {
    private typealias Point = SIMD2<Float>

    private static func scene() -> SnowWorkshop {
        let sim = SnowSimulation(width: 800, height: 500, snowfall: .off)
        sim.thaws = false
        let workshop = SnowWorkshop(sim)
        workshop.topInset = 32
        return workshop
    }

    private static func tick(_ w: SnowWorkshop, frames: Int = 1) {
        for _ in 0..<frames {
            w.simulation.step(dt: 1.0 / 60, cursor: Point(-1000, -1000))
            w.step(1.0 / 60)
        }
    }

    private static func center(_ f: SnowFigure) -> Point { f.base + Point(0, f.radius) }

    private static func fill(_ bed: SnowLayer) {
        for i in 0..<bed.count { bed.set(i, 10) }
        bed.refreshTop()
    }

    private static func packAndRoll() {
        let w = scene()
        let bed = w.simulation.snowBeds[0]
        precondition(!w.begin(Point(90, 6), time: 0), "Air cannot be rolled into a ball")
        fill(bed)
        let before = bed.heights.reduce(0,+)
        precondition(w.begin(Point(90, 6), time: 1))
        let ball = w.held!
        let r = ball.radius
        let packed = bed.heights.reduce(0,+)
        precondition(packed < before && w.simulation.shaping)
        precondition(!w.begin(Point(400, 6), time: 1.01))
        w.drag(Point(175, 6), time: 1.2)
        precondition(ball.radius > r && bed.heights.reduce(0,+) < packed)
        precondition(bed.heights[bed.clampedIndex(at: 135)] < 10)
        w.drag(Point(580, 6), time: 1.3)
        precondition(ball.radius <= 32 && ball.angle != 0)
        w.end(time: 1.31)
        precondition(w.held == nil && !w.simulation.shaping && ball.velocity == .zero)
        tick(w, frames: 40)
        precondition(ball.support === bed)
    }

    private static func boundaries() {
        let w = scene()
        let f = w.quick(true)
        precondition(f.isSnowman && w.hit(center(f)) === f)
        precondition(w.begin(center(f), time: 0))
        w.drag(Point(-30, 700), time: 0.1)
        precondition(f.base.x >= f.margin && f.base.y + f.height <= 468)
        w.drag(Point(1000, -80), time: 0.2)
        precondition(f.base.x <= 800 - f.margin && f.base.y >= 0)
        w.end(time: 0.21)
        tick(w)
        precondition(f.velocity == .zero && f.support === w.simulation.snowBeds[0])
    }

    private static func stack() {
        let w = scene()
        let bottom = w.quick(false)
        precondition(bottom.stackAge == 0 && bottom.age == 0)
        for count in 2...3 {
            tick(w, frames: 6)
            precondition(bottom.stackAge > 0 && bottom.age >= bottom.stackAge)
            let incoming = w.quick(false)
            precondition(w.begin(center(incoming), time: 1))
            w.drag(bottom.base + Point(0, bottom.height + incoming.radius), time: 1.2)
            precondition(w.target === bottom)
            w.end(time: 1.21)
            precondition(w.figures.count == 1 && w.figures[0] === bottom)
            precondition(bottom.stackAge == 0)
            precondition(bottom.radii.count == count && bottom.isSnowman == (count == 3))
            for i in 1..<count { precondition(bottom.radii[i-1] > bottom.radii[i] && bottom.radii[i] > 0) }
        }
        let fourth = w.quick(false)
        precondition(w.begin(center(fourth), time: 2))
        w.drag(center(bottom), time: 2.2)
        precondition(w.target == nil)
        w.cancel()
        precondition(w.figures.count == 2 && bottom.radii.count == 3)
    }

    private static func ledge(dx: CGFloat = 0, blockers: [CGRect] = []) -> WindowSurface {
        WindowSurface(id: 1, frame: CGRect(x: 60 + dx, y: 90, width: 680, height: 120),
                      blockers: blockers, isDock: false)
    }

    private static func pickupArea() {
        let w = scene()
        w.simulation.updateWindows([ledge()], interval: 0.1)
        let bed = w.simulation.snowBeds[1]
        let x: Float = 242
        let i = bed.clampedIndex(at: x)
        let edge = Float(ledge().frame.maxY)
        precondition(!w.canRoll(at: Point(x, edge)))
        fill(bed)
        precondition(!w.canRoll(at: Point(x, edge - 0.25)))
        precondition(w.canStart(Point(x, edge - 1)))
        precondition(w.canRoll(at: Point(x, edge)))
        precondition(w.canRoll(at: Point(x, bed.surface(i) + 6)))
        precondition(!w.canRoll(at: Point(x, bed.surface(i) + 6.5)))
        precondition(w.canStart(Point(x, bed.surface(i) + 9)))
        for y in 195...245 where w.canRoll(at: Point(x, Float(y))) {
            precondition(w.canStart(Point(x, Float(y))))
        }
        // Fresh powder in the neighbouring column cannot start a ball here.
        bed.set(i, 0)
        bed.refreshTop()
        precondition(!w.canRoll(at: Point(x, edge)))
        precondition(!w.begin(Point(x, edge), time: 1))
    }

    private static func handBuiltSnowman() {
        let w = scene()
        w.simulation.updateWindows([ledge()], interval: 0.1)
        let bed = w.simulation.snowBeds[1]
        fill(bed)
        var time = 0.0
        var hand = Point.zero
        func press(_ p: Point) -> SnowFigure {
            hand = p
            time += 0.25
            precondition(w.canRoll(at: p) && w.canStart(p) && w.begin(p, time: time))
            return w.held!
        }
        func move(_ to: Point) {
            let from = hand
            let count = max(1, Int(max(abs(to.x - from.x), abs(to.y - from.y)) / 5))
            for frame in 1...count {
                hand = from + (to - from) * (Float(frame) / Float(count))
                time += 1.0 / 60
                w.drag(hand, time: time)
                tick(w)
            }
        }
        func release() {
            time += 1.0 / 60
            w.drag(hand, time: time)
            w.end(time: time)
            tick(w, frames: 6)
        }

        // Reverse through the freshly cleared track with a slightly raised hand.
        let base = press(Point(116, 214))
        let initialRadius = base.radius
        move(Point(159, 221))
        move(Point(212, 217))
        move(Point(184, 227))
        let angle = base.angle
        precondition(bed.heights[bed.clampedIndex(at: 164)] < 0.35)
        move(Point(145, 225))
        precondition(base.angle > angle + 0.8 && abs(base.base.y - bed.origin.y) < 2)
        move(Point(207, 208))
        move(Point(278, 220))
        move(Point(343, 214))
        release()
        precondition(base.support === bed && base.radius > initialRadius)

        // Drop the second ball straight onto the body.
        _ = press(Point(604, 211))
        move(Point(543, 225))
        move(Point(485, 214))
        move(Point(425, 248))
        move(center(base) + Point(7, -6))
        precondition(w.target === base)
        release()
        precondition(base.radii.count == 2 && w.figures.count == 1)

        // Lift the head and let go slightly high and to the right.
        let head = press(Point(692, 215))
        move(Point(633, 208))
        move(Point(591, 258))
        let high = base.base.y + base.height + head.radius + 34
        move(Point(base.base.x + 84, high))
        precondition(w.target == nil)
        move(Point(base.base.x + 30, high))
        precondition(w.target === base)
        release()
        precondition(w.figures.count == 1 && w.figures.first === base && base.isSnowman)
        precondition(base.support === bed && w.held == nil && !w.simulation.shaping)
    }

    private static func carryFromTopEdge() {
        let w = scene()
        w.topInset = 0
        let high = WindowSurface(id: 2, frame: CGRect(x: 60, y: 170, width: 600, height: 329))
        w.simulation.updateWindows([high], interval: 0.1)
        fill(w.simulation.snowBeds[1])
        precondition(!w.canRoll(at: Point(180, 493)))
        precondition(w.canRoll(at: Point(180, 498)) && w.canStart(Point(180, 498)))
        let edge = Point(180, 499.5)
        precondition(w.canRoll(at: edge) && w.canStart(edge))
        precondition(w.begin(edge, time: 0))
        let ball = w.held!
        precondition(ball.base.y + ball.height <= 496.01)
        w.drag(Point(196, 495), time: 0.08)
        w.drag(Point(210, 435), time: 0.25)
        precondition(abs(center(ball).y - 435) < 0.1)
        w.drag(Point(270, 248), time: 0.65)
        w.drag(Point(360, ball.radius + 2), time: 1.2)
        w.end(time: 1.35)
        tick(w, frames: 10)
        precondition(ball.support === w.simulation.snowBeds[0] && w.hit(center(ball)) === ball)
    }

    private static func tossAndLand() {
        let w = scene()
        let sim = w.simulation
        sim.updateWindows([ledge()], interval: 0.1)
        let bed = sim.snowBeds[1]
        let f = w.quick(false)
        precondition(w.begin(center(f), time: 0))
        w.drag(Point(380, 335), time: 0.8)
        w.drag(Point(400, 375), time: 0.86)
        w.end(time: 0.87)
        precondition(f.velocity.y > 0 && f.support == nil)
        let launch = f.base
        tick(w)
        precondition(f.base.y > launch.y)
        tick(w, frames: 100)
        precondition(f.support === bed && abs(f.base.y - 210) < 1)
        let x = f.base.x
        sim.updateWindows([ledge(dx: 8)], interval: 0.1)
        tick(w)
        precondition(abs(f.base.x - x - 8) < 0.1 && f.support === bed)
        sim.updateWindows([], interval: 0.05)
        tick(w, frames: 80)
        precondition(f.support === sim.snowBeds.first && f.base.y < 1)
    }

    private static func reboundAndBrake() {
        let w = scene()
        let ball = w.quick(false)
        precondition(w.begin(center(ball), time: 0))
        w.drag(Point(120, 300), time: 1)
        w.drag(Point(180, 300), time: 1.08)
        w.end(time: 1.085)
        precondition(ball.velocity.x > 150 && ball.support == nil)
        var rises = 0
        var lastSpeed = ball.velocity.y
        for _ in 0..<90 {
            tick(w)
            if ball.velocity.y > 0 && lastSpeed <= 0 { rises += 1 }
            lastSpeed = ball.velocity.y
            if ball.support != nil { break }
        }
        precondition(rises == 1 && ball.support === w.simulation.snowBeds.first)
        let x = ball.base.x, angle = ball.angle
        tick(w, frames: 30)
        precondition(ball.base.x > x + 2 && ball.angle < angle)
        let resting = ball.base.x
        tick(w, frames: 25)
        precondition(ball.base.x == resting)
    }

    private static func rideAndLean() {
        let w = scene()
        w.simulation.updateWindows([ledge()], interval: 0.1)
        let snowman = w.quick(true)
        precondition(w.begin(center(snowman), time: 0))
        w.drag(Point(350, 210 + snowman.radius - 4), time: 1)
        w.end(time: 1.2)
        tick(w, frames: 3)
        precondition(snowman.support === w.simulation.snowBeds[1])
        w.simulation.updateWindows([ledge(dx: 48)], interval: 0.05)
        tick(w)
        precondition(abs(snowman.base.x - 398) < 1 && snowman.tilt > 0 && snowman.tilt <= 0.15)
        tick(w, frames: 90)
        precondition(abs(snowman.tilt) < 0.001)
        w.simulation.updateWindows([], interval: 0.1)
        for _ in 0..<60 {
            tick(w)
            precondition(snowman.velocity.y <= 0)
            if snowman.support === w.simulation.snowBeds.first { break }
        }
        precondition(snowman.support === w.simulation.snowBeds.first)
        precondition(snowman.landingAge < 0.04 && snowman.landingStrength > 0.5)
    }

    private static func maskedSnow() {
        let w = scene()
        w.simulation.updateWindows([ledge(blockers: [CGRect(x: 100, y: 180, width: 200, height: 110)])], interval: 0.1)
        let bed = w.simulation.snowBeds[1]
        fill(bed)
        precondition(!w.canStart(Point(150, 216)))
        precondition(!w.canRoll(at: Point(150, 216)))
        precondition(w.begin(Point(310, 216), time: 0))
        w.drag(Point(120, 216), time: 0.2)
        for i in 0..<bed.count where !bed.visible[i] { precondition(bed.heights[i] == 10) }
        precondition(bed.heights[bed.clampedIndex(at: 310)] < 10)
        w.cancel()
        precondition(w.held == nil && !w.simulation.shaping)
    }

    private static func cancelAndClear() {
        let w = scene()
        let a = w.quick(false), b = w.quick(false)
        precondition(w.begin(center(a), time: 0))
        w.drag(center(b), time: 0.01)
        precondition(w.target === b)
        w.cancel()
        precondition(w.held == nil && w.target == nil && !w.simulation.shaping)
        precondition(w.figures.count == 2 && a.velocity == .zero && !b.isSnowman)
        precondition(w.begin(center(a), time: 2))
        w.clear()
        w.end(time: 2.2)
        tick(w)
        precondition(w.figures.isEmpty && w.held == nil && w.target == nil && !w.simulation.shaping)
    }

    private static func crumble() {
        let w = scene()
        let f = w.quick(true)
        tick(w, frames: 60)
        precondition(w.begin(center(f), time: 1))
        w.breakApart(f)
        precondition(w.figures.isEmpty && w.held == nil && !w.simulation.shaping)
        let powder = w.simulation.spriteCount
        precondition(powder > 0)
        w.breakApart(f)
        precondition(w.simulation.spriteCount == powder)
        tick(w, frames: 100)
        precondition(w.simulation.pileTop > 0, "A crumbled figure should return snow to the drift")
    }

    private static func limit() {
        let w = scene()
        let f = w.quick(false)
        precondition(w.begin(center(f), time: 1))
        for i in 0..<55 { w.quick(i.isMultiple(of: 3)) }
        precondition(w.figures.count == 48 && Set(w.figures.map(\.id)).count == 48)
        precondition(w.held === f && w.figures.contains { $0 === f })
        w.cancel()
        tick(w, frames: 8)
        precondition(w.figures.allSatisfy { $0.base.x.isFinite && $0.base.y.isFinite })
    }

    static func run() {
        packAndRoll()
        boundaries()
        stack()
        pickupArea()
        handBuiltSnowman()
        carryFromTopEdge()
        tossAndLand()
        reboundAndBrake()
        rideAndLean()
        maskedSnow()
        cancelAndClear()
        crumble()
        limit()
        print("13 проверок лепки и движения фигур пройдены.")
    }
}
