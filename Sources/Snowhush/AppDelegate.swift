import AppKit
import MetalKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var device: MTLDevice!
    private var screens: [ScreenSnow] = []
    private lazy var settings = SnowSettings()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var subscriptions = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var screensAsleep = false
    private var screenLocked = false
    private var sessionInactive = false
    private var paused = false
    private let power = PowerMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()
        guard let device = MTLCreateSystemDefaultDevice() else {
            fail("Приложению нужна поддержка Metal.")
            return
        }
        self.device = device
        syncScreens()
        guard !screens.isEmpty else {
            fail("Не удалось запустить отрисовку на экране.")
            return
        }
        prepareControls()
        observeSystem()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.showControls() }
    }

    private func fail(_ reason: String) {
        if !NSScreen.screens.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Пороша"
            alert.informativeText = reason
            alert.runModal()
        }
        NSApp.terminate(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showControls()
        return true
    }

    private func prepareControls() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem.button?.toolTip = "Пороша"
        popover.behavior = .transient
        let panel = SnowControls(
            settings: settings,
            makeBall: { [weak self] in self?.create(snowman: false) },
            makeSnowman: { [weak self] in self?.create(snowman: true) },
            clear: { [weak self] in self?.clearSnow() },
            quit: { NSApp.terminate(nil) }
        )
        let controller = NSHostingController(rootView: panel)
        popover.contentViewController = controller
        popover.contentSize = controller.view.fittingSize
        settings.$paused.sink { [weak self] paused in
            guard let self else { return }
            let symbol = paused ? "pause.circle" : "snowflake"
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: "Пороша")
            icon?.isTemplate = true
            self.statusItem.button?.image = icon
            guard paused != self.paused else { return }
            self.paused = paused
            self.screens.forEach { $0.setHidden(paused) }
            self.updateActivity()
        }.store(in: &subscriptions)
        settings.$intensity.dropFirst().sink { [weak self] value in
            Preferences.snowfall = value
            self?.screens.forEach { $0.simulation.snowfall = value }
        }.store(in: &subscriptions)
        settings.$thaws.dropFirst().sink { [weak self] enabled in
            Preferences.meltSnow = enabled
            self?.screens.forEach { $0.simulation.thaws = enabled }
        }.store(in: &subscriptions)
        settings.$onWindows.dropFirst().sink { [weak self] enabled in
            Preferences.snowOnWindows = enabled
            if !enabled { self?.screens.forEach { $0.dropWindowSnow() } }
        }.store(in: &subscriptions)
    }

    @objc private func togglePopover() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            settings.paused.toggle()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showControls()
        }
    }

    private func showControls() {
        guard let button = statusItem?.button, !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func create(snowman: Bool) {
        guard !paused else { return }
        let mouse = NSEvent.mouseLocation
        let display = screens.first { $0.screen.frame.contains(mouse) } ?? screens.first
        display?.workshop.quick(snowman)
        popover.performClose(nil)
    }

    private func clearSnow() {
        let direction = screens.first?.simulation.breezeDirection ?? -1
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for snow in screens {
            snow.workshop.clear()
            snow.simulation.blowAway(direction: direction, calm: calm)
        }
    }

    // MARK: - Displays

    /// One overlay per display: new displays get snow, removed ones lose theirs, the rest follow resolution changes.
    private func syncScreens() {
        let current = NSScreen.screens
        let ids = Set(current.compactMap(\.displayID))
        for gone in screens where !ids.contains(gone.displayID) { gone.close() }
        screens.removeAll { !ids.contains($0.displayID) }

        for screen in current {
            if let existing = screens.first(where: { $0.displayID == screen.displayID }) {
                existing.fit(to: screen)
            } else if let snow = ScreenSnow(screen: screen, device: device, snowOnWindows: { [weak self] in self?.settings.onWindows ?? false }) {
                if paused { snow.setHidden(true) }
                snow.apply(power.budget)
                screens.append(snow)
            }
        }
        updateActivity()
    }

    // MARK: - System

    private func observeSystem() {
        power.changed = { [unowned self] in screens.forEach { $0.apply(power.budget) } }
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()

        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.screensAsleep = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.screensAsleep = false }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.sessionInactive = true }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.sessionInactive = false }
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.screenLocked = true }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.screenLocked = false }
        observe(.default, NSWindow.didChangeOcclusionStateNotification) { _ in }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.syncScreens() }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.screens.forEach { $0.spaceChanged() } }
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { $0.screens.forEach { $0.watchWindows() } }
    }

    private func observe(
        _ center: NotificationCenter,
        _ name: Notification.Name,
        object: AnyObject? = nil,
        _ change: @escaping (AppDelegate) -> Void
    ) {
        observers.append(center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            guard let self else { return }
            change(self)
            self.updateActivity()
        })
    }

    private func updateActivity() {
        let awake = !paused && !screensAsleep && !screenLocked && !sessionInactive
        for snow in screens {
            snow.setActive(awake && snow.window.occlusionState.contains(.visible))
        }
    }
}
