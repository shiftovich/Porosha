import AppKit

/// Exercise the same hit tests, button events, timer samples and layers as the
/// desktop, using an offscreen non-activating panel. No system events are sent.
enum OverlayTests {
    @MainActor static func run() {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 720, height: 420)
        let host = OverlayPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.ignoresMouseEvents = true
        host.isOpaque = false
        host.backgroundColor = .clear
        let sim = SnowSimulation(width: 720, height: 420, snowfall: .steady, seed: 104)
        sim.primingSnow()
        sim.snowfall = .off
        sim.thaws = false
        let surface = WindowSurface(id: 17, frame: CGRect(x: 20, y: 20, width: 670, height: 160))
        sim.updateWindows([surface], interval: 1/60)
        let bed = sim.snowBeds[1]
        let work = SnowWorkshop(sim)
        let view = SculptureView(frame: rect, workshop: work)
        let hostView = NSView(frame: rect)
        hostView.wantsLayer = true
        let snow = NSView(frame: rect)
        let scene = SnowScene(size: rect.size, scale: 2)
        snow.layer = scene.root
        snow.wantsLayer = true
        hostView.addSubview(snow)
        hostView.addSubview(view)
        host.contentView = hostView
        defer { host.close() }

        var t: Double = 1
        func sample(_ p: XY, buttons: Int = 0, flags: NSEvent.ModifierFlags = [], blocked: Bool = false) {
            t += 1/48
            view.prepare(cursor: p, flags: flags, buttons: buttons, time: t, blocked: blocked)
            sim.step(dt: 1/48, cursor: p)
            scene.display(sim)
            view.present(1/48, cursor: p)
        }
        func send(_ kind: NSEvent.EventType, _ p: XY, flags: NSEvent.ModifierFlags = []) {
            t += 1/48
            let point = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))
            let event = NSEvent.mouseEvent(with: kind, location: point, modifierFlags: flags,
                               timestamp: t, windowNumber: host.windowNumber, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)!
            let recipient = hostView.hitTest(point)
            precondition(recipient === view && view.acceptsFirstMouse(for: event))
            switch kind {
            case .leftMouseDown: recipient!.mouseDown(with: event)
            case .leftMouseDragged: recipient!.mouseDragged(with: event)
            case .leftMouseUp: recipient!.mouseUp(with: event)
            case .rightMouseDown: recipient!.rightMouseDown(with: event)
            default: preconditionFailure("Unexpected test event")
            }
        }
        let halo = view.layer!.sublayers!.first { $0 is CAShapeLayer }!
        let start = XY(112, 183)
        let titleBar = XY(112, 170)
        sample(titleBar)
        precondition(host.ignoresMouseEvents && halo.isHidden)
        sample(start, buttons: 1)
        sample(XY(153, 183), buttons: 1)
        precondition(!view.isTracking && host.ignoresMouseEvents && work.figures.isEmpty)
        sample(start, flags: [.command])
        precondition(host.ignoresMouseEvents)
        sample(start, blocked: true)
        precondition(host.ignoresMouseEvents)
        sample(titleBar)
        let before = bed.heights
        sample(start)
        sample(XY(130, 184))
        sample(start)
        precondition(!host.ignoresMouseEvents, "not accepting clicks")
        precondition(!halo.isHidden, "missing halo")
        precondition(before == bed.heights, "changed columns " + String(describing: bed.heights.indices.filter { before[$0] != bed.heights[$0] }))
        send(.leftMouseDown, start)
        send(.leftMouseUp, start)
        precondition(work.figures.isEmpty && !view.isTracking && before == bed.heights)

        // Roll three distinct balls on the window and join them without Option.
        sample(start)
        send(.leftMouseDown, start)
        send(.leftMouseDragged, XY(130, 185))
        sample(XY(130, 185), buttons: 1)
        let base = work.held!
        let smallRadius = base.radius
        send(.leftMouseDragged, XY(295, 182))
        sample(XY(295, 182), buttons: 1)
        precondition(!host.ignoresMouseEvents && base.radius > smallRadius && base.angle != 0)
        precondition(bed.heights.reduce(0,+) < before.reduce(0,+))
        send(.leftMouseUp, XY(295, 182))
        sample(XY(295, 280))
        precondition(base.support === bed && work.figures.count == 1 && host.ignoresMouseEvents)
        for k in 2...3 {
            let a = k == 2 ? XY(670, 182) : XY(464, 184)
            let b = k == 2 ? XY(520, 188) : XY(385, 183)
            sample(a)
            precondition(!host.ignoresMouseEvents)
            send(.leftMouseDown, a)
            send(.leftMouseDragged, b)
            let held = work.held!
            let aim = base.base + XY(12, base.height + held.radius)
            send(.leftMouseDragged, aim)
            sample(aim, buttons: 1)
            precondition(work.target === base && !halo.isHidden && halo.zPosition > 4)
            let moving = view.layer!.sublayers!.first { $0.zPosition == 4 }!
            precondition(abs(moving.position.x - CGFloat(base.base.x)) < 0.01)
            let away = aim + XY(100, 20)
            send(.leftMouseDragged, away)
            sample(away, buttons: 1)
            precondition(work.target == nil && halo.isHidden)
            send(.leftMouseDragged, aim)
            send(.leftMouseUp, aim)
            sample(XY(35, 80))
            precondition(work.figures.count == 1 && base.radii.count == k && !view.isTracking)
        }
        precondition(base.isSnowman)
        let center = base.base + XY(0, base.radius)
        sample(center)
        send(.leftMouseDown, center)
        let carried = center + XY(-65, 25)
        send(.leftMouseDragged, carried)
        precondition(work.held === base)
        send(.leftMouseUp, carried)
        sample(carried)
        send(.rightMouseDown, carried, flags: [.option])
        sample(XY(250, 90))
        precondition(work.figures.isEmpty && !view.layer!.sublayers!.contains { $0.contents != nil })

        // If AppKit consumes the first click, recover only from a visibly
        // armed area. The end of a sampled drag must not start a second ball.
        let floor = XY(120, 4)
        sample(floor)
        sample(floor, buttons: 1)
        sample(XY(237, 6), buttons: 1)
        precondition(view.isTracking && work.held != nil)
        sample(XY(245, 6))
        precondition(!view.isTracking && work.figures.count == 1)
        sample(XY(450, 4), flags: [.option])
        send(.leftMouseDown, XY(450, 4), flags: [.option])
        send(.leftMouseDragged, XY(492, 5), flags: [.option])
        t += 0.2
        sample(XY(492, 5))
        precondition(work.held == nil && work.figures.count == 2)
        view.stop()
        precondition(host.ignoresMouseEvents && halo.isHidden && !sim.shaping)
        print("Проверены обычное перетаскивание, три снежка с окна, стыковка, перенос и потеря событий.")
    }
}
