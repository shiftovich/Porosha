import AppKit
import simd

/// Light the drifts from the local clock, without reading the desktop image.
final class SceneLight {
    private(set) var light = SIMD3<Float>(repeating: 1)
    let shadowTint = SIMD4<Float>(0.6, 0.78, 0.96, 0.24)
    private var updatedAt: CFTimeInterval = -.infinity

    func invalidate() { updatedAt = -.infinity }

    func update(now: CFTimeInterval) {
        guard now - updatedAt > 60 else { return }
        updatedAt = now
        light = Self.daylight(at: Date())
    }

    /// Clock-based rather than solar: close enough for mood, and needs no location.
    private static func daylight(at date: Date) -> SIMD3<Float> {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Float(parts.hour ?? 12) + Float(parts.minute ?? 0) / 60
        func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        let day = smoothstep(6, 8.5, hour) * (1 - smoothstep(17.5, 20.5, hour))
        let golden = min(1, exp(-pow((hour - 7.6) / 1.1, 2)) + exp(-pow((hour - 18.6) / 1.2, 2)))
        let night = SIMD3<Float>(0.86, 0.89, 0.97)
        let warm = SIMD3<Float>(1, 0.965, 0.915)
        let base = night + (SIMD3<Float>(repeating: 1) - night) * day
        return base + (warm - base) * golden * 0.55
    }
}
