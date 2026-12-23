import Foundation
import simd

private struct Stream {
    var state: UInt64
    mutating func unit() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(state >> 40) / 16777216
    }
    mutating func between(_ a: Float, _ b: Float) -> Float { a + unit() * (b-a) }
}

struct Crystal {
    var p: XY
    var v: XY
    var style: Int
    var diameter: Float
    var opacity: Float
    var phase: Float
    var rotation: Float
    var spin: Float
    var reach: Float
    var weight: Float
    var ttl: Float = 0
    var source: UInt32? = nil
    var accent: Bool { style < 3 }
    var size: Float { diameter * (accent ? 0.92 + 0.08 * cos(phase) : 1) }
    var alpha: Float { opacity * (ttl > 0 ? min(1, ttl*3) : (0.92 + 0.08 * sin(phase))) }
}

final class SnowSimulation {
    let width: Float
    let height: Float
    var snowfall: Snowfall
    var thaws = true
    var shaping = false
    var wind: Float = 0
    var lowPower = false
    var reduceMotion = false
    var windowDepth: Float = 14
    private(set) var snowBeds: [SnowLayer]
    private(set) var flakes: [Crystal] = []
    private(set) var puffs: [Crystal] = []
    private var breeze: Stream
    private var sills: [UInt32: SnowLayer] = [:]
    private var collisions: [SnowLayer] = []
    private var elapsed: Float = 0
    private var settle: Float = 0
    private var cursorLast: XY?
    private var clearWait: Float = 0
    private var previous: [WindowSurface]?
    private var primed = false
    private var seedWindows = false
    private var previousDepth: Float?
    private let debrisLimit = 720
    private var ground: SnowLayer { snowBeds[0] }
    var spriteCount: Int { flakes.count + puffs.count }
    var pileTop: Float { ground.top }
    var hasSnow: Bool { snowBeds.contains { $0.top > 0.15 } }

    init(width: Float, height: Float, snowfall: Snowfall, seed: UInt64 = .random(in: 1...UInt64.max)) {
        self.width = width
        self.height = height
        self.snowfall = snowfall
        breeze = Stream(state: seed)
        let floor = SnowLayer(0, at: .zero, span: width, depth: 27)
        snowBeds = [floor]
        collisions = [floor]
    }

    func primingSnow() {
        guard !primed && snowfall != .off else { return }
        primed = true
        seedWindows = true
        for i in 0..<ground.count {
            let x = ground.centerX(i)
            ground.set(i, 7.8 + 1.4 * sin(x * 0.037) + 1.25 * sin(x * 0.016) + breeze.between(0,0.45))
        }
        ground.refreshTop()
        for _ in 0..<population { flakes.append(fresh(inAir: true)) }
    }

    func updateWindows(_ surfaces: [WindowSurface], interval: Float) {
        if surfaces == previous && previousDepth == windowDepth && !seedWindows { return }
        let initial = seedWindows
        seedWindows = false
        previousDepth = windowDepth
        previous = surfaces
        var updated: [UInt32: SnowLayer] = [:]
        var next = [ground]
        for entry in surfaces where entry.id > 0 && updated[entry.id] == nil {
            let rect = entry.frame
            guard rect.width >= 52, rect.width <= 65536, rect.maxY >= 1, rect.maxY <= CGFloat(height) + 0.75,
                  rect.maxX > 0, rect.minX < CGFloat(width), rect.maxY.isFinite, rect.minX.isFinite else { continue }
            let inset: Float = entry.isDock ? 10 : 14
            let position = XY(Float(rect.minX) + inset, min(height-6, Float(rect.maxY)-0.6))
            let span = Float(rect.width) - 2*inset
            let limit = min(max(0, windowDepth), height - position.y - 0.25)
            let bed: SnowLayer
            if let existing = sills[entry.id] {
                bed = existing
                let shift = position - bed.origin
                let delta = simd_length(shift)
                let velocity = shift / max(1/140, min(0.24, interval))
                let speed = simd_length(velocity)
                if delta > 0.5 && abs(span-bed.width) < 4 {
                    let share = 1 - exp(-delta * (0.0034 + min(speed * 0.000015, 0.019)))
                    shed(bed, share: share, momentum: velocity)
                }
                bed.lastMotion = velocity
                bed.origin = position
                bed.fit(span)
                bed.limit = limit
                if bed.top > limit {
                    for i in 0..<bed.count { bed.set(i, bed.heights[i]) }
                    bed.refreshTop()
                }
            } else {
                bed = SnowLayer(entry.id, at: position, span: span, depth: limit, dock: entry.isDock)
                if initial {
                    for i in 0..<bed.count {
                        bed.set(i, 1.85 + 0.7 * sin(Float(i)*0.21) + breeze.between(0,0.5))
                    }
                    bed.refreshTop()
                }
            }
            bed.mask(entry.blockers, screenWidth: width)
            updated[entry.id] = bed
            next.append(bed)
        }
        for b in snowBeds.dropFirst() where updated[b.id] == nil { shed(b, share: 1, momentum: .zero) }
        snowBeds = next
        collisions = next.sorted { $0.origin.y > $1.origin.y }
        sills = updated
    }

    func resetWindows() {
        snowBeds = [ground]
        previous = nil
        collisions = [ground]
        sills.removeAll()
        puffs.removeAll(keepingCapacity: true)
        cursorLast = nil
    }

    func clear() {
        seedWindows = false
        for bed in snowBeds {
            for i in 0..<bed.count { bed.set(i,0) }
            bed.refreshTop()
        }
        puffs.removeAll(keepingCapacity: true)
        flakes.removeAll(keepingCapacity: true)
        clearWait = 0.6
    }

    private func shed(_ bed: SnowLayer, share: Float, momentum: XY) {
        guard bed.top > 0 else { return }
        // Release neighbouring columns in patches. A fast slide throws more
        // dense crumbs, a small shake loosens only soft grains at the surface.
        let impulse = simd_clamp(momentum * 0.17, XY(-240,-120), XY(240,180))
        var saved: Float = 0
        let ripple = breeze.between(0,6)
        for i in 0..<bed.count {
            let h = bed.heights[i]
            let fraction = share >= 0.995 ? 1 : min(1, share * (1 + sin(Float(i)*0.27+ripple)*0.32))
            let amount = h * fraction
            bed.set(i, h-amount)
            guard bed.visible[i] && amount > 0.001 else { continue }
            saved += amount * bed.columnWidth
            if saved > 8 || (saved > 0.22 && breeze.unit() < saved/12) || i == bed.count-1 {
                let point = XY(bed.centerX(i), bed.floor(i) + h - amount*0.5)
                let toss = XY(breeze.between(-46,46), breeze.between(-12,94))
                puff(point, impulse * breeze.between(0.1,1) + toss, saved, from: bed.id)
                saved = 0
            }
        }
        bed.refreshTop()
    }

    private func puff(_ p: XY, _ v: XY, _ mass: Float, from: UInt32? = nil, shine: Bool = false) {
        guard puffs.count < debrisLimit else { return }
        let size = shine ? breeze.between(4,10) : min(13, 1.9 + sqrt(mass)*1.24)
        puffs.append(Crystal(p: p, v: v, style: shine ? 6 : (mass >= 8 ? 5 : 3), diameter: size,
                             opacity: breeze.between(0.66,1), phase: 0, rotation: breeze.between(0,6.28),
                             spin: breeze.between(-6,6), reach: 0, weight: mass,
                             ttl: shine ? breeze.between(0.24,0.6) : 3.4, source: from))
    }

    func sparkle(at point: XY, count: Int) {
        for i in 0..<min(max(0,count), reduceMotion ? 3 : 50) {
            let dir = breeze.between(0.06,3.08)
            let vec = XY(cos(dir), sin(dir))
            puff(point + vec * breeze.between(0,7), vec * breeze.between(45,142), 0, shine: i%3 == 0)
        }
    }

    func crumble(at point: XY, radius: Float) {
        let pieces = Int(max(radius,10))
        for _ in 0..<pieces {
            let dir = breeze.between(-0.45,3.6)
            let u = XY(cos(dir), sin(dir))
            puff(point + u * breeze.between(0,radius), u * breeze.between(26,185), radius*radius*1.4/Float(pieces))
        }
        sparkle(at: point, count: 8)
    }

    private var population: Int {
        let perMillion: Float
        switch snowfall {
        case .off: return 0
        case .light: perMillion = 88
        case .steady: perMillion = 187
        case .heavy: perMillion = 382
        case .variable: perMillion = 200 + 120 * sin(elapsed * 0.16) + 30 * sin(elapsed * 0.49)
        }
        let scale: Float = lowPower || reduceMotion ? 0.63 : 1
        return min(900, max(18,Int(width * height * perMillion * scale / 1_000_000)))
    }

    private func fresh(inAir: Bool) -> Crystal {
        let depth = breeze.unit()
        let style = depth > 0.928 ? Int(breeze.unit()*3) : (depth > 0.46 ? 3 : 4)
        let size = style < 3 ? breeze.between(9,16) : 1.85 + 4.65*depth*depth
        let pos = XY(breeze.unit()*width, inAir ? breeze.unit()*height : height+breeze.between(6,60))
        return Crystal(p: pos, v: XY(0, -25-depth*64), style: style, diameter: size,
                       opacity: 0.42 + 0.53*depth, phase: breeze.between(0,6.28),
                       rotation: breeze.between(0,6.28), spin: breeze.between(-1.4,1.4),
                       reach: 0.42+depth, weight: breeze.unit() < 0.81 ? 4 + 12 * depth : 0)
    }

    private func deposit(_ c: Crystal, previous: Float) -> Bool {
        guard c.weight > 0 && c.v.y <= 0 else { return false }
        let y = c.p.y - 0.32*c.diameter
        for bed in collisions where c.source != bed.id {
            if bed.origin.y > previous + 2 { continue }
            if bed.origin.y + bed.top < y { continue }
            guard let i = bed.index(at: c.p.x), bed.visible[i], y <= bed.surface(i) else { continue }
            bed.dust(i, volume: c.weight)
            return true
        }
        return false
    }

    // The pointer entrains nearby flakes and combs a narrow furrow through
    // drifts. While rolling, the workshop alone is allowed to remove snow.
    private func stir(_ point: XY, dt: Float) -> XY {
        defer { cursorLast = point }
        guard let last = cursorLast, !shaping, !reduceMotion else { return .zero }
        let shift = point - last
        let distance = simd_length(shift)
        if distance < 0.35 || distance > 160 { return .zero }
        let speed = shift / max(dt, 0.008)
        let force = min(1, distance / 15)
        for bed in snowBeds where point.y > bed.origin.y-3 && point.y < bed.origin.y+bed.top+6 {
            let lo = bed.clampedIndex(at: point.x - 8)
            let hi = bed.clampedIndex(at: point.x + 8)
            var changed = false
            for i in lo...hi where bed.visible[i] && abs(bed.centerX(i)-point.x) < 8 {
                let h = bed.heights[i]
                let cut = min(h*0.56, max(0,bed.surface(i) - point.y + 3)) * force
                if cut < 0.18 { continue }
                bed.set(i,h-cut)
                changed = true
                let v = XY(min(150,max(-150,speed.x*0.2)) + breeze.between(-28,28), breeze.between(20,105))
                puff(XY(bed.centerX(i),bed.surface(i)+1), v, cut * bed.columnWidth)
            }
            if changed { bed.refreshTop() }
        }
        return simd_clamp(speed, XY(repeating:-700), XY(repeating:700))
    }

    func step(dt frame: Float, cursor: XY) {
        let dt = min(0.07, max(0.0001, frame))
        elapsed += dt
        clearWait = max(0, clearWait-dt)
        let breezeSpeed = wind*67 + 11*sin(elapsed*0.67) + 8*sin(elapsed*0.23)
        let wake = stir(cursor, dt: dt)
        let target = clearWait > 0 ? 0 : population
        if flakes.count > target { flakes.removeLast(min(9, flakes.count-target)) }
        for _ in 0..<min(14,max(0,target-flakes.count)) { flakes.append(fresh(inAir: false)) }
        let motion: Float = reduceMotion ? 0.55 : 1
        for i in flakes.indices {
            var c = flakes[i]
            let oldY = c.p.y
            let time = dt * motion
            c.phase += time * (0.55 + c.reach*0.7)
            let gust = sin(c.phase + c.p.y*0.003)*15 + 8*cos(elapsed*0.8 + c.p.x*0.007)
            c.v.x += (c.reach*(breezeSpeed+gust)-c.v.x)*min(1,2.7*time)
            c.v.y += ((-13-55*c.reach+6*cos(c.phase))-c.v.y)*time
            let d = c.p-cursor
            let range = simd_length_squared(d)
            if range < 4900 { c.v += wake * (1-range/4900)*time*4 }
            c.rotation += time * (c.spin + c.v.x*0.014)
            c.p += c.v*time
            if c.p.x < -9 { c.p.x += width+18 }
            if c.p.x > width+9 { c.p.x -= width+18 }
            if c.p.y < -9 || deposit(c, previous: oldY) { c = fresh(inAir: false) }
            flakes[i] = c
        }
        var j = puffs.count
        while j > 0 {
            j -= 1
            var c = puffs[j]
            let y = c.p.y
            c.ttl -= dt
            c.v.x += (breezeSpeed-c.v.x) * min(dt*1.7,1)
            c.v.y -= (c.style == 6 ? 225 : 828 + c.v.y*1.45)*dt
            c.rotation += c.spin*dt
            c.p += c.v*dt
            let landed = deposit(c, previous: y)
            if landed || c.ttl <= 0 || c.p.y < -12 || c.p.x < -20 || c.p.x > width+20 {
                puffs.swapAt(j, puffs.count-1)
                puffs.removeLast()
                if landed && c.style == 5 && !reduceMotion {
                    for _ in 0..<3 {
                        puff(c.p, XY(breeze.between(-61,61),breeze.between(32,85)),0)
                    }
                }
            } else { puffs[j] = c }
        }
        settle += dt
        if settle >= 0.18 {
            for bed in snowBeds { bed.soften(dt: settle, melts: thaws) }
            settle = 0
        }
    }
}
