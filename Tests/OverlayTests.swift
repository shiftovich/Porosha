import AppKit

/// Feed events to our own view in an offscreen panel. No system events are sent.
enum OverlayTests {
    @MainActor static func run() {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 720, height: 420)
        let host = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.ignoresMouseEvents = true
        let sim = SnowSimulation(width: 720, height: 420, snowfall: .steady)
        sim.primingSnow()
        let work = SnowWorkshop(sim)
        let view = SculptureView(frame: rect, workshop: work)
        host.contentView = NSView(frame: rect)
        host.contentView?.addSubview(view)
        defer { host.close() }
        func event(_ kind: NSEvent.EventType, _ x: Double, _ y: Double, _ time: Double,
                   _ flags: NSEvent.ModifierFlags = [.option]) -> NSEvent {
            NSEvent.mouseEvent(with: kind, location: CGPoint(x: x, y: y), modifierFlags: flags,
                               timestamp: time, windowNumber: host.windowNumber, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: event(.leftMouseDown, 110, 4, 1, []))
        precondition(work.held == nil && host.ignoresMouseEvents)
        view.mouseDown(with: event(.leftMouseDown, 110, 4, 1))
        precondition(work.held != nil)
        view.mouseDragged(with: event(.leftMouseDragged, 200, 6, 1.3))
        view.present(1/60, cursor: SIMD2(200,6))
        precondition(!host.ignoresMouseEvents)
        view.mouseUp(with: event(.leftMouseUp, 200, 6, 1.4))
        precondition(work.figures.count == 1 && work.held == nil && host.ignoresMouseEvents)
        view.present(1/60, cursor: SIMD2(200,90))
        let ball = work.figures[0]
        precondition(ball.radius > 10 && !view.isFlipped)
        let stamps = view.layer!.sublayers!.filter { $0.contents != nil }
        precondition(stamps.count == 1 && abs(stamps[0].position.x - 200) < 0.1)
        view.rightMouseDown(with: event(.rightMouseDown, 200, Double(ball.base.y + ball.radius), 2))
        view.present(1/60, cursor: SIMD2(200,90))
        precondition(work.figures.isEmpty && !view.layer!.sublayers!.contains { $0.contents != nil })
        print("Проверены события мыши и слои фигур на скрытой панели.")
    }
}
