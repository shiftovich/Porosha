import CoreGraphics
import Foundation
import simd

/// Coordinates use the simulation's lower-left origin. A figure is carried as one piece.
final class SnowFigure {
    let id: Int
    var base: SIMD2<Float>
    var radii: [Float]
    var velocity: SIMD2<Float> = .zero
    var support: SnowLayer?
    var offset: Float = 0
    var hidden = false
    var angle: Float = 0
    var age: Float = 0
    var stackAge: Float = 10
    var landingAge: Float = 10
    var landingStrength: Float = 0
    var tilt: Float = 0
    fileprivate var tiltSpeed: Float = 0
    fileprivate var carrierSpeed: Float = 0
    fileprivate var cruise: Float = 0
    fileprivate var rebound = false
    var radius: Float { radii[0] }
    var isSnowman: Bool { radii.count == 3 }

    init(id: Int, base: SIMD2<Float>, radii: [Float]) {
        self.id = id
        self.base = base
        self.radii = radii
    }

    var centers: [Float] {
        var result = [radius]
        for i in radii.indices.dropFirst() {
            result.append(result[i-1] + (radii[i-1] + radii[i]) * 0.87)
        }
        return result
    }

    var height: Float { centers.last! + radii.last! * (isSnowman ? 2.1 : 1) }
    var margin: Float { isSnowman ? max(radii[1] * 2, radius) : radius }

    func contains(_ point: SIMD2<Float>) -> Bool {
        guard !hidden else { return false }
        let delta = point - base
        let p = SIMD2(delta.x * cos(tilt) + delta.y * sin(tilt),
                      delta.y * cos(tilt) - delta.x * sin(tilt))
        if isSnowman && abs(p.x) < radii[2] * 1.28 && p.y > centers[2] && p.y < height { return true }
        for (y, r) in zip(centers, radii) {
            if simd_length_squared(p - SIMD2(0,y)) <= (r + 4) * (r + 4) { return true }
        }
        return false
    }

    func stand(on bed: SnowLayer, at index: Int) {
        support = bed
        offset = base.x - bed.origin.x
        base.y = max(0, bed.surface(index) - min(1.8, bed.heights[index] * 0.28))
        velocity = .zero
        hidden = false
    }

    /// Compress the top ball a little. Redistribute its snow so even three equal
    /// balls make a stable taper, regardless of the order they were picked up.
    func combined(with other: SnowFigure) -> [Float] {
        let all = radii + other.radii
        let weights: [Float] = all.count == 3 ? [1, 0.78, 0.61] : [1, 0.78]
        let area = all.reduce(Float(0)) { $0 + $1 * $1 }
        let bottom = min(32, max(13.2, sqrt(area / weights.reduce(Float(0)) { $0 + $1 * $1 })))
        return weights.map { bottom * $0 }
    }
}

final class SnowWorkshop {
    typealias Point = SIMD2<Float>
    let simulation: SnowSimulation
    private(set) var figures: [SnowFigure] = []
    private(set) var held: SnowFigure?
    private(set) var target: SnowFigure?
    private var nextID = 0
    private var grip = Point.zero
    private var lastPoint = Point.zero
    private var lastTime = 0.0
    private var dragVelocity = Point.zero
    private weak var rollingOn: SnowLayer?
    private var rollHeight: Float = 0
    private var ceiling: Float { max(90, simulation.height - topInset - 4) }
    var topInset: Float = 0

    init(_ simulation: SnowSimulation) { self.simulation = simulation }

    private func clamp(_ x: Float, margin: Float) -> Float {
        let r = min(margin, simulation.width / 2)
        return min(simulation.width - r, max(r, x))
    }

    private func make(_ base: Point, _ radii: [Float]) -> SnowFigure {
        if figures.count >= 48, let oldest = figures.first(where: { $0 !== held }) {
            breakApart(oldest)
        }
        let f = SnowFigure(id: nextID, base: base, radii: radii)
        nextID += 1
        figures.append(f)
        return f
    }

    #if POROSHA_TESTS
    /// Fixtures for isolated physics and rendering tests.
    @discardableResult
    func quick(_ snowman: Bool) -> SnowFigure {
        let radii: [Float] = snowman ? [25, 19.5, 15.25] : [16]
        let x = clamp(simulation.width * 0.82 - Float(nextID % 8) * 60, margin: 46)
        let bed = simulation.snowBeds.first!
        let i = bed.clampedIndex(at: x)
        let figure = make(Point(x, bed.surface(i) + 1), radii)
        figure.stackAge = 0
        figure.stand(on: bed, at: i)
        return figure
    }
    #endif

    private func inside(_ p: Point) -> Bool {
        p.x >= 0 && p.x < simulation.width && p.y >= 0 && p.y < simulation.height - topInset
    }

    /// The first contact needs snow right under the pointer. Without Option,
    /// the window's title bar must remain available even on a crowded desktop.
    private func drift(near p: Point, precise: Bool = false) -> SnowLayer? {
        var closest: SnowLayer?
        var distance: Float = .infinity
        for bed in simulation.snowBeds {
            guard let i = bed.index(at: p.x), bed.visible[i], bed.heights[i] > 0.35 else { continue }
            let d = p.y - bed.surface(i)
            if precise {
                let top = bed.windowTop ?? bed.floor(i)
                if top > simulation.height - 2 {
                    // A maximized window has no space above its top edge.
                    // Only the actual painted strip is draggable in that case.
                    guard p.y >= bed.floor(i), d <= 0 else { continue }
                } else {
                    guard p.y >= top, d <= 6 else { continue }
                }
            } else {
                guard p.y >= bed.floor(i) - 3, d <= 12 else { continue }
            }
            guard abs(d) < distance else { continue }
            distance = abs(d)
            closest = bed
        }
        return closest
    }

    func canRoll(at point: Point) -> Bool {
        inside(point) && drift(near: point, precise: true) != nil
    }

    func hit(_ point: Point) -> SnowFigure? { figures.last { $0.contains(point) } }

    func canStart(_ point: Point) -> Bool {
        inside(point) && (hit(point) != nil || drift(near: point) != nil)
    }

    /// Remember the uncompressed surface. Once a ball is in motion it can
    /// cross its own track and small bare patches without losing contact.
    private func roll(at p: Point) -> SnowLayer? {
        if let bed = rollingOn, simulation.snowBeds.contains(where: { $0 === bed }),
           let i = bed.index(at: p.x), bed.visible[i] {
            let height = p.y - bed.floor(i)
            if height >= -7 && height <= max(rollHeight, bed.heights[i]) + 10 { return bed }
        }
        rollingOn = drift(near: p, precise: true) ?? drift(near: p)
        guard let bed = rollingOn else { return nil }
        rollHeight = max(p.y - bed.origin.y, bed.heights[bed.clampedIndex(at: p.x)])
        return bed
    }

    /// Take a rounded bite out of just the exposed columns. The amount removed
    /// is measured as cross-sectional area, in the same units as the drifts.
    private func scoop(_ bed: SnowLayer, x: Float, reach: Float, budget: Float) -> Float {
        guard budget > 0.01 else { return 0 }
        let start = bed.clampedIndex(at: x - reach), end = bed.clampedIndex(at: x + reach)
        var amount: Float = 0
        for i in start...end where bed.visible[i] {
            let u = (bed.centerX(i) - x) / reach
            let h = bed.heights[i]
            let take = min(h * 0.84 * max(0, 1 - u * u), (budget - amount) / bed.columnWidth)
            if take > 0 {
                bed.set(i, h - take)
                amount += take * bed.columnWidth
            }
        }
        if amount > 0 { bed.refreshTop() }
        return amount
    }

    @discardableResult
    func begin(_ point: Point, time: Double) -> Bool {
        guard held == nil, inside(point) else { return false }
        let f: SnowFigure
        rollingOn = nil
        if let existing = hit(point) {
            f = existing
            figures.removeAll { $0 === existing }
            figures.append(f)
            grip = point - f.base
        } else if let source = roll(at: point) {
            let amount = scoop(source, x: point.x, reach: 13, budget: 360)
            let radius = sqrt(64 + amount * 0.55)
            let x = clamp(point.x, margin: radius)
            // Keep the whole ball in reach even if the window touches the menu bar.
            let y = min(ceiling - 2 * radius, source.surface(source.clampedIndex(at: x)) - 1)
            f = make(Point(x, max(0, y)), [radius])
            grip = Point(0, radius)
        } else { return false }
        held = f
        f.support = nil
        f.velocity = .zero
        f.carrierSpeed = 0
        f.cruise = 0
        f.rebound = false
        dragVelocity = .zero
        lastPoint = point
        lastTime = time
        simulation.shaping = true
        return true
    }

    func drag(_ point: Point, time: Double) {
        guard let f = held else { return }
        let delta = point - lastPoint
        let distance = simd_length(delta)
        if distance > 0.15 {
            let elapsed = Float(max(1.0 / 200, time - lastTime))
            dragVelocity = dragVelocity * 0.35 + delta / elapsed * 0.65
            lastTime = time
        }
        if f.radii.count == 1 {
            let steps = min(64, Int(distance / 5) + 1)
            if distance > 0.15 {
                for i in 1...steps {
                    let p = lastPoint + delta * (Float(i) / Float(steps))
                    let wasRolling = rollingOn != nil
                    guard let source = roll(at: p) else {
                        if wasRolling { grip = Point(0, f.radius) }
                        continue
                    }
                    let room = (32 * 32 - f.radius * f.radius) / 0.55
                    let area = scoop(source, x: p.x, reach: max(9, f.radius * 0.83), budget: room)
                    f.radii[0] = min(32, sqrt(f.radius * f.radius + area * 0.55))
                    f.angle -= delta.x / (Float(steps) * f.radius)
                }
            }
        }
        var pos = point - grip
        if let source = rollingOn {
            pos.y = source.surface(source.clampedIndex(at: point.x)) - 1
        }
        f.base = Point(clamp(pos.x, margin: f.margin), max(0, min(ceiling - f.height, pos.y)))
        lastPoint = point
        target = candidate(for: f, pointer: point)
    }

    private func candidate(for moving: SnowFigure, pointer: Point) -> SnowFigure? {
        guard !moving.isSnowman else { return nil }
        var result: SnowFigure?
        var best: Float = .infinity
        for f in figures where f !== moving && !f.hidden && f.radii.count + moving.radii.count <= 3 {
            // Aim with either the cursor or the centre of a ball grabbed off-axis.
            // Allow more lateral play over the top than when parking side by side.
            let top = f.base.y + f.height
            let gap = moving.base.y - top
            let y = max(pointer.y, moving.base.y)
            let dx = min(abs(moving.base.x - f.base.x), abs(pointer.x - f.base.x))
            let reach = y >= top - 6 ? max(27, min(44, f.radius + 0.6 * moving.radius + 8))
                                     : max(18, f.radius + 6)
            let direct = f.contains(pointer)
            guard direct || (dx <= reach && y >= f.base.y - 6 && gap <= 31 + moving.radius * 0.5) else { continue }
            let distance = (direct ? 0 : 100) + dx + max(0, gap) * 0.65
            guard distance < best else { continue }
            let proposed = SnowFigure(id: f.id, base: f.base, radii: f.combined(with: moving))
            guard f.base.y + proposed.height <= ceiling else { continue }
            result = f
            best = distance
        }
        return result
    }

    /// Show a temporary fit without changing the path of the mouse or the ball.
    var snapPreview: Point? {
        guard let target, let held else { return nil }
        let overlap = (target.radii.last! + held.radius) * 0.13
        return target.base + Point(0, target.height - overlap)
    }

    func end(time: Double, toss: Bool = true) {
        guard let f = held else { return }
        if let onto = target, candidate(for: f, pointer: lastPoint) === onto {
            onto.radii = onto.combined(with: f)
            onto.angle = 0
            onto.stackAge = 0
            onto.cruise = 0
            onto.rebound = false
            onto.velocity = .zero
            onto.tiltSpeed += min(1.2, max(-1.2, -dragVelocity.x * 0.0015))
            onto.base.x = clamp(onto.base.x, margin: onto.margin)
            if let support = onto.support { onto.offset = onto.base.x - support.origin.x }
            figures.removeAll { $0 === f }
            simulation.sparkle(at: onto.base + Point(0, onto.height * 0.56), count: onto.isSnowman ? 40 : 15)
        } else {
            // The bottom of a figure, rather than the point where it was
            // grabbed, decides whether a placement is close enough to a sill.
            if let support = placement(for: f), rollingOn != nil || !toss || f.radii.count > 1
                || time - lastTime > 0.075 || simd_length(dragVelocity) < 450 {
                f.stand(on: support.bed, at: support.i)
            } else if toss && rollingOn == nil && time - lastTime < 0.08 && f.radii.count == 1 && simd_length(dragVelocity) > 330 {
                f.velocity = simd_clamp(dragVelocity * 0.62, Point(-860,-780), Point(860,680))
            }
            simulation.sparkle(at: f.base + Point(0,3), count: 6)
        }
        held = nil
        target = nil
        simulation.shaping = false
        rollingOn = nil
    }

    private func placement(for f: SnowFigure) -> (bed: SnowLayer, i: Int)? {
        var closest: (SnowLayer, Int)?
        var distance: Float = 10
        for layer in simulation.snowBeds {
            guard let i = layer.index(at: f.base.x), layer.visible[i] else { continue }
            let surface = layer.surface(i)
            let gap = abs(f.base.y - surface)
            if gap < distance && surface + f.height <= ceiling {
                closest = (layer, i)
                distance = gap
            }
        }
        return closest
    }

    func breakApart(_ f: SnowFigure) {
        guard figures.contains(where: { $0 === f }) else { return }
        if f === held { cancel() }
        if f === target { target = nil }
        figures.removeAll { $0 === f }
        for (r,y) in zip(f.radii, f.centers) {
            simulation.crumble(at: f.base + Point(0,y), radius: r)
        }
    }

    func cancel() {
        target = nil
        end(time: 0, toss: false)
        simulation.shaping = false
    }

    func clear() {
        held = nil
        target = nil
        rollingOn = nil
        figures.removeAll()
        simulation.shaping = false
    }

    func step(_ dt: Float) {
        guard !figures.isEmpty, dt.isFinite, dt > 0 else { return }
        let beds = simulation.snowBeds
        let elapsed = min(0.1, dt)
        let steps = max(1, Int(ceil(elapsed * 120)))
        let h = elapsed / Float(steps)
        for f in figures {
            f.age += elapsed
            f.stackAge += elapsed
            if f !== held, let bed = f.support {
                let active = beds.contains { $0 === bed }
                let x = bed.origin.x + f.offset
                if active && bed.index(at: x) != nil && abs(x - clamp(x, margin: f.margin)) < 0.5 {
                    // The whole stack rides the ledge. Its centre of gravity
                    // lags the feet when the window starts and stops moving.
                    let dx = x - f.base.x
                    let measured = min(1400, max(-1400, dx / elapsed))
                    let change = (measured - f.carrierSpeed) * (1 - exp(-elapsed * 22))
                    f.carrierSpeed += change
                    if f.radii.count > 1 { f.tiltSpeed += change * 0.007 }
                    f.base.x = x
                } else {
                    let inherited = min(320, max(-320, f.carrierSpeed * 0.45))
                    detach(f, speed: inherited + f.cruise)
                }
            }
            for _ in 0..<steps {
                f.landingAge += h
                if f.radii.count > 1 {
                    f.tiltSpeed += (-174 * f.tilt - 12 * f.tiltSpeed) * h
                    f.tilt = max(-0.15, min(0.15, f.tilt + f.tiltSpeed * h))
                    if abs(f.tilt) >= 0.15 { f.tiltSpeed *= 0.2 }
                }
                if f === held { continue }
                if let bed = f.support, travel(f, on: bed, dt: h) { continue }
                freeFall(f, beds: beds, dt: h)
            }
        }
        if let held { target = candidate(for: held, pointer: lastPoint) }
    }

    private func detach(_ f: SnowFigure, speed: Float) {
        f.velocity = Point(speed, 0)
        f.cruise = 0
        f.carrierSpeed = 0
        f.hidden = false
        f.support = nil
        f.rebound = false
    }

    /// Roll until friction stops the ball, or until its centre passes the edge.
    /// Fresh powder absorbs more energy than a bare sill.
    private func travel(_ f: SnowFigure, on bed: SnowLayer, dt: Float) -> Bool {
        if abs(f.cruise) > 0 {
            let old = f.cruise
            let depth = bed.heights[bed.clampedIndex(at: f.base.x)]
            let braking = 440 + min(12, depth) * 26
            let speed = max(0, abs(old) - braking * dt)
            f.cruise = old > 0 ? speed : -speed
            let x = f.base.x + (old + f.cruise) * dt * 0.5
            let bounded = clamp(x, margin: f.margin)
            if bounded != x { f.cruise *= -0.3 }
            f.angle -= (bounded - f.base.x) / f.radius
            f.base.x = bounded
        }
        guard let i = bed.index(at: f.base.x), bed.surface(i) + f.height <= ceiling else {
            detach(f, speed: f.cruise)
            return false
        }
        f.stand(on: bed, at: i)
        f.hidden = !bed.visible[i]
        return true
    }

    private func freeFall(_ f: SnowFigure, beds: [SnowLayer], dt: Float) {
        let previous = f.base
        let before = f.velocity
        f.velocity.y = max(-1250, f.velocity.y - dt * 1490)
        f.velocity.x *= exp(-dt * 0.95)
        f.base += (before + f.velocity) * (dt * 0.5)
        let x = clamp(f.base.x, margin: f.margin)
        if x != f.base.x { f.velocity.x *= -0.45; f.base.x = x }
        if f.base.y + f.height > ceiling {
            f.base.y = max(0, ceiling - f.height)
            f.velocity.y = min(0, f.velocity.y)
        }
        if f.radii.count == 1 { f.angle -= (f.base.x - previous.x) / f.radius }
        guard f.velocity.y <= 0 else { return }
        var highest: (bed: SnowLayer, index: Int, surface: Float)?
        for bed in beds {
            guard let i = bed.index(at: x), bed.visible[i] else { continue }
            let y = bed.surface(i)
            guard f.base.y <= y && (!bed.opensAtEdges || previous.y >= bed.floor(i) - 3),
                  y > (highest?.surface ?? -.infinity), y + f.height <= ceiling else { continue }
            highest = (bed, i, y)
        }
        guard let surface = highest else {
            // Keep the figure reachable even if a display becomes too small.
            if f.base.y <= 0 { f.base.y = 0; f.velocity = .zero }
            return
        }
        let impact = -f.velocity.y
        if impact > 80 {
            f.landingAge = 0
            f.landingStrength = min(1, impact / 700)
            simulation.sparkle(at: Point(x,surface.surface), count: 4 + Int(14 * f.landingStrength))
        }
        let depth = min(15, surface.bed.heights[surface.index])
        if f.radii.count == 1 {
            if !f.rebound && impact > 300 && ceiling - surface.surface - f.height > 5 {
                // One short, soft rebound. A snowball compresses on impact.
                f.rebound = true
                f.base.y = surface.surface
                f.velocity.y = min(190, impact * (0.235 - depth * 0.007))
                f.velocity.x *= 0.82
                return
            }
            f.cruise = f.velocity.x * (0.74 - depth * 0.02)
        } else if impact > 110 {
            let direction: Float = f.id.isMultiple(of: 2) ? 1 : -1
            f.tiltSpeed += direction * f.landingStrength * 1.15
        }
        f.rebound = false
        f.stand(on: surface.bed, at: surface.index)
    }
}
