import AppKit
import SwiftUI
import Combine

final class SnowApp: NSObject, NSApplicationDelegate {
    let settings = SnowSettings()
    private var status: NSStatusItem!
    private let popover = NSPopover()
    private var displays: [Display] = []
    private var timer: Timer?
    private var stateChange: AnyCancellable?
    private var previousFrame = 0.0
    private var previousScan = 0.0
    private var sleeping = false
    private var inactive = false
    private var lowPower = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            button.target = self
            button.action = #selector(click)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Пороша")
        }
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: SnowControls(
            settings: settings,
            makeBall: { [weak self] in self?.create(false) },
            makeSnowman: { [weak self] in self?.create(true) },
            clear: { [weak self] in
                self?.displays.forEach { display in
                    display.interaction.stop()
                    display.workshop.clear()
                    display.field.clear()
                }
            },
            quit: { NSApp.terminate(nil) }
        ))
        if let controller = popover.contentViewController { popover.contentSize = controller.view.fittingSize }
        stateChange = settings.$paused.sink { [weak self] paused in
            self?.setRunning(!paused)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            workspace.addObserver(self, selector: #selector(change(_:)), name: name, object: nil)
        }
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(change(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        nc.addObserver(self, selector: #selector(change(_:)), name: .NSProcessInfoPowerStateDidChange, object: nil)
        setupDisplays()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.showControls()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControls()
        return true
    }

    @objc private func change(_ note: Notification) {
        switch note.name {
        case NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification:
            sleeping = true
        case NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification:
            sleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: inactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: inactive = false
        case NSWorkspace.activeSpaceDidChangeNotification:
            for display in displays { display.interaction.stop(); display.field.resetWindows() }
            previousScan = 0
            return
        case NSApplication.didChangeScreenParametersNotification:
            setupDisplays()
            return
        default: break
        }
        setRunning(!settings.paused)
    }

    private func setupDisplays() {
        let screens = NSScreen.screens
        let primaryTop = screens.first?.frame.maxY ?? 0
        var previous = displays
        displays = screens.map { screen in
            if let index = previous.firstIndex(where: { $0.matches(screen, primaryTop: primaryTop) }) {
                return previous.remove(at: index)
            }
            return Display(screen: screen, primaryTop: primaryTop)
        }
        previous.forEach { display in
            display.interaction.stop()
            display.panel.close()
        }
        setRunning(!settings.paused)
    }

    private func setRunning(_ enabled: Bool) {
        let icon = enabled ? "snowflake" : "pause.circle"
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: "Пороша")
        image?.isTemplate = true
        status.button?.image = image
        status.button?.toolTip = "Пороша · Настройки снегопада"
        timer?.invalidate()
        timer = nil
        guard enabled, !sleeping, !inactive, !displays.isEmpty else {
            displays.forEach { $0.interaction.stop(); $0.panel.orderOut(nil) }
            return
        }
        previousScan = 0
        previousFrame = CACurrentMediaTime()
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        startTimer(idle: false)
    }

    private func startTimer(idle: Bool) {
        timer?.invalidate()
        let period = idle ? 0.5 : 1.0 / (lowPower ? 24 : 48)
        let next = Timer(timeInterval: period, repeats: true) { [weak self] _ in self?.tick() }
        next.tolerance = period * 0.1
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.066, max(0.001, now - previousFrame))
        previousFrame = now
        let interval = now - previousScan
        let dragging = NSEvent.pressedMouseButtons & 1 != 0 && !displays.contains { $0.workshop.held != nil }
        if interval >= (dragging ? 0.029 : (lowPower ? 0.25 : 0.135)) {
            previousScan = now
            if let list = WindowGeometry.read() {
                for display in displays { display.sync(list, interval: interval, onWindows: settings.onWindows) }
            }
            if popover.isShown { updateAvailability() }
            let idle = displays.allSatisfy(\.inFullScreen)
            if idle != ((timer?.timeInterval ?? 0) > 0.4) { startTimer(idle: idle) }
        }
        let cursor = NSEvent.mouseLocation
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for display in displays {
            display.draw(dt, settings: settings, mouse: cursor, lowPower: lowPower, calm: calm)
        }
    }

    private var chosenDisplay: Display? {
        let point = popover.isShown ? popover.contentViewController?.view.window?.frame : nil
        let location = point.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        let selected = displays.first { $0.panel.frame.contains(location) }
            ?? displays.first { $0.panel.screen == status.button?.window?.screen } ?? displays.first
        return selected
    }

    private func updateAvailability() {
        let full = chosenDisplay?.inFullScreen ?? true
        if settings.fullScreen != full { settings.fullScreen = full }
    }

    private func create(_ snowman: Bool) {
        guard let display = chosenDisplay, !display.inFullScreen else { return }
        popover.performClose(nil)
        display.workshop.quick(snowman)
    }

    @objc private func click() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            settings.paused.toggle()
        } else if popover.isShown {
            popover.performClose(nil)
        } else { showControls() }
    }

    private func showControls() {
        guard let button = status.button, !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        updateAvailability()
        popover.contentViewController?.view.window?.makeKey()
    }
}

let app = NSApplication.shared
let delegate = SnowApp()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
