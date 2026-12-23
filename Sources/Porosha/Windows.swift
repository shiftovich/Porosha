import AppKit

struct Ledge: Equatable {
    let id: UInt32
    let rect: CGRect
    var dock = false
}

// Quartz supplies a front-to-back list. Only rectangles and numeric metadata are used.
enum WindowGeometry {
    static func read() -> [Ledge]? {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                   kCGNullWindowID) as? [[String: Any]] else { return nil }
        return parse(info, ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    static func parse(_ info: [[String: Any]], ownPID: Int32) -> [Ledge] {
        let dockLevel = Int(CGWindowLevelForKey(.dockWindow))
        return info.compactMap { entry in
            guard let layer = entry[kCGWindowLayer as String] as? Int,
                  layer == 0 || layer == dockLevel,
                  (entry[kCGWindowOwnerPID as String] as? Int32) != ownPID,
                  (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0.08,
                  let id = entry[kCGWindowNumber as String] as? UInt32, id != 0,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 90, rect.height >= 32, rect.width < 65536, rect.height < 65536,
                  rect.minX.isFinite, rect.minY.isFinite else { return nil }
            let dock = layer == dockLevel
            if dock && (rect.height > 150 || rect.width < 2 * rect.height) { return nil }
            return Ledge(id: id, rect: rect, dock: dock)
        }
    }

    /// Convert top-down global Quartz rectangles to bottom-up panel positions.
    static func local(_ list: [Ledge], frame: CGRect) -> [WindowSurface] {
        var inFront: [CGRect] = []
        var result: [WindowSurface] = []
        for window in list where frame.intersects(window.rect) {
            let rect = CGRect(x: window.rect.minX - frame.minX, y: frame.maxY - window.rect.maxY,
                              width: window.rect.width, height: window.rect.height)
            if window.dock && abs(rect.minY) > 16 { continue }
            let blockers = inFront.filter { $0.minY < rect.maxY + 2 && $0.maxY >= rect.maxY - 2 }
            result.append(WindowSurface(id: window.id, frame: rect, blockers: blockers, isDock: window.dock))
            inFront.append(rect)
        }
        return result
    }
}

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class Display {
    private let screenID: NSNumber?
    private let scale: CGFloat
    let panel: OverlayPanel
    let field: SnowSimulation
    let scene: SnowScene
    let workshop: SnowWorkshop
    let interaction: SculptureView
    let quartzFrame: CGRect
    let fullFrame: CGRect
    private(set) var inFullScreen = false
    private var onWindows = true

    func matches(_ screen: NSScreen, primaryTop: CGFloat) -> Bool {
        let full = screen.frame
        return screenID == screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            && scale == screen.backingScaleFactor
            && fullFrame == CGRect(x: full.minX, y: primaryTop - full.maxY, width: full.width, height: full.height)
            && quartzFrame.minY == primaryTop - screen.visibleFrame.maxY
    }

    init(screen: NSScreen, primaryTop: CGFloat) {
        screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        scale = screen.backingScaleFactor
        let full = screen.frame
        let top = screen.visibleFrame.maxY
        let frame = CGRect(x: full.minX, y: full.minY, width: full.width, height: top - full.minY)
        fullFrame = CGRect(x: full.minX, y: primaryTop - full.maxY, width: full.width, height: full.height)
        quartzFrame = CGRect(x: full.minX, y: primaryTop - top, width: frame.width, height: frame.height)
        field = SnowSimulation(width: Float(frame.width), height: Float(frame.height), snowfall: .steady)
        scene = SnowScene(size: frame.size, scale: screen.backingScaleFactor)
        workshop = SnowWorkshop(field)
        let bounds = CGRect(origin: .zero, size: frame.size)
        interaction = SculptureView(frame: bounds, workshop: workshop)
        panel = OverlayPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let view = NSView(frame: bounds)
        view.wantsLayer = true
        view.setAccessibilityElement(false)
        let snowfall = NSView(frame: bounds)
        snowfall.layer = scene.root
        snowfall.wantsLayer = true
        view.addSubview(snowfall)
        view.addSubview(interaction)
        panel.contentView = view
        panel.setFrame(frame, display: false)
        field.primingSnow()
    }

    func sync(_ windows: [Ledge], interval: Double, onWindows: Bool) {
        let visible = windows.filter { $0.rect.intersects(fullFrame) }
        let full = visible.first(where: { !$0.dock })?.rect.contains(fullFrame.insetBy(dx: 1, dy: 1)) ?? false
        if full != inFullScreen || self.onWindows != onWindows {
            inFullScreen = full
            self.onWindows = onWindows
            field.resetWindows()
            if full {
                interaction.stop()
                panel.orderOut(nil)
            }
        }
        if !full {
            let surfaces = onWindows ? WindowGeometry.local(visible, frame: quartzFrame) : []
            field.updateWindows(surfaces, interval: Float(interval))
        }
    }

    func draw(_ dt: Double, settings: SnowSettings, mouse: CGPoint, lowPower: Bool, calm: Bool, overControls: Bool) {
        guard !inFullScreen else { return }
        let cursor = XY(Float(mouse.x - panel.frame.minX), Float(mouse.y - panel.frame.minY))
        interaction.prepare(cursor: cursor, blocked: overControls)
        field.snowfall = settings.intensity
        field.wind = Float(settings.wind)
        field.thaws = settings.thaws
        field.lowPower = lowPower
        field.reduceMotion = calm
        field.step(dt: Float(dt), cursor: cursor)
        scene.display(field)
        interaction.present(Float(dt), cursor: cursor)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}
