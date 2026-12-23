import Foundation
import CoreGraphics
import simd

typealias XY = SIMD2<Float>

/// All coordinates are in points, local to one display, Y up.
struct WindowSurface: Equatable {
    let id: UInt32
    let frame: CGRect
    var blockers: [CGRect] = []
    var isDock = false

    func shifted(by dx: CGFloat) -> WindowSurface {
        WindowSurface(id: id, frame: frame.offsetBy(dx: dx, dy: 0), blockers: blockers, isDock: isDock)
    }
}

enum Snowfall: String, CaseIterable {
    case off, light, steady, heavy, variable
    var title: String {
        switch self {
        case .light: "Лёгкий"
        case .steady: "Обычный"
        case .heavy: "Сильный"
        case .variable: "Переменный"
        case .off: "Пауза"
        }
    }
}

/// Profile samples are attached to a sill. Newly exposed parts keep their snow.
final class SnowLayer {
    let id: UInt32
    var origin: XY
    var base: XY { origin }
    var isDock: Bool
    var windowTop: Float?
    let columnWidth: Float = 3
    var opensAtEdges: Bool { id != 0 }
    var count: Int { heights.count }
    var width: Float { Float(count) * columnWidth }
    var heights: [Float] = []
    var visible: [Bool] = []
    var top: Float = 0
    var limit: Float
    var revision = 1
    var lastMotion: XY = .zero

    init(_ id: UInt32, at position: XY, span: Float, depth: Float, dock: Bool = false) {
        self.id = id
        origin = position
        isDock = dock
        limit = depth
        fit(span)
    }

    func fit(_ span: Float) {
        let expected = max(1, min(22000, Int(ceil(span / columnWidth))))
        if expected == count { return }
        if count > expected {
            heights.removeLast(count - expected)
        } else {
            heights += Array(repeating: 0, count: expected - count)
        }
        visible = Array(repeating: true, count: expected)
        refreshTop()
    }

    func mask(_ obstacles: [CGRect], screenWidth: Float) {
        let occluding = obstacles.filter { Float($0.minY) < origin.y + 2 && Float($0.maxY) >= origin.y - 2 }
        var changed = false
        for i in heights.indices {
            let x = centerX(i)
            let clear = x >= 0 && x <= screenWidth && !occluding.contains {
                Float($0.minX) - 1 < x && x < Float($0.maxX) + 1
            }
            if clear != visible[i] { visible[i] = clear; changed = true }
        }
        if changed { revision &+= 1 }
    }

    func centerX(_ i: Int) -> Float { origin.x + columnWidth * (0.5 + Float(i)) }
    func floor(_ i: Int) -> Float { origin.y }
    func surface(_ i: Int) -> Float { origin.y + heights[i] }
    func index(at x: Float) -> Int? {
        let t = (x - origin.x) / columnWidth
        return (t >= 0 && t < Float(count)) ? Int(t) : nil
    }
    func clampedIndex(at x: Float) -> Int {
        Int(max(0, min(Float(count - 1), (x - origin.x) / columnWidth)))
    }
    func set(_ i: Int, _ h: Float) { heights[i] = min(limit, max(0, h)) }
    func refreshTop() { top = heights.max() ?? 0; revision &+= 1 }

    /// Fresh snow packs down into a bell-shaped patch. Remaining room varies
    /// gently with position so a full drift retains its rolling silhouette.
    func dust(_ i: Int, volume: Float) {
        let radius = min(7, 2 + Int(sqrt(volume) * 0.6))
        let peak = volume / (Float(radius + 1) * columnWidth)
        var changed = false
        for j in max(0, i-radius)...min(count-1, i+radius) where visible[j] {
            let t = Float(j-i) / Float(radius+1)
            let x = Float(j) + Float(id % 71)
            let cap = limit * (0.84 + 0.093 * sin(x * 0.079) + 0.06 * sin(x * 0.237))
            let next = min(cap, heights[j] + peak * pow(1 - t*t, 2))
            if next > heights[j] {
                heights[j] = next
                top = max(top, next)
                changed = true
            }
        }
        if changed { revision &+= 1 }
    }

    func soften(dt: Float, melts: Bool) {
        if top <= 0 { return }
        var changed = false
        // A small avalanche once neighbouring slopes exceed the friction threshold.
        for i in 1..<count where visible[i-1] && visible[i] {
            let difference = heights[i] - heights[i-1]
            if abs(difference) > 2.15 {
                let transfer = (difference - (difference > 0 ? 2.15 : -2.15)) * 0.38
                heights[i-1] += transfer
                heights[i] -= transfer
                changed = true
            }
        }
        if melts {
            for i in heights.indices where heights[i] > 0 {
                heights[i] = max(0, heights[i] - dt * (0.025 + max(0, heights[i] - limit*0.38) * 0.043))
            }
            changed = true
        }
        if changed { refreshTop() }
    }
}
