import AppKit

/// A click-through overlay. Only a deliberate Option gesture on snow can
/// temporarily open the main panel to mouse input. The Dock never takes input.
final class OverlayWindow: NSPanel {
    static let belowDockLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)
    static let snowLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)

    init(screen: NSScreen, level: NSWindow.Level = OverlayWindow.snowLevel) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        self.level = level
        sharingType = .none
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
