import AppKit

enum IntegrationTests {
    @MainActor static func run() {
        settings()
        geometry()
        scene()
        greeting()
        print("Проверены координаты окон, настройки, снежинки и приветствие.")
    }

    private static func settings() {
        let domain = "local.porosha.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let settings = SnowSettings(defaults: defaults)
        precondition(settings.onWindows && settings.thaws && !settings.paused)
        settings.paused = true
        settings.onWindows = false
        settings.thaws = false
        settings.wind = -0.7
        settings.intensity = .variable
        let restored = SnowSettings(defaults: defaults)
        precondition(!restored.paused && !restored.onWindows && !restored.thaws)
        precondition(restored.wind == -0.7 && restored.intensity == .variable)
    }

    private static func geometry() {
        let left = CGRect(x: -1280, y: 120, width: 1280, height: 800)
        func info(_ id: UInt32, _ rect: CGRect, _ pid: Int32 = 13, _ alpha: Double = 1) -> [String: Any] {
            [kCGWindowNumber as String: id, kCGWindowLayer as String: 0,
             kCGWindowOwnerPID as String: pid, kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: rect.dictionaryRepresentation]
        }
        let front = CGRect(x: -1100, y: 225, width: 240, height: 210)
        let rear = CGRect(x: -1190, y: 300, width: 700, height: 400)
        let list = WindowGeometry.parse([info(1, left, 999), info(2, left, 20, 0), info(3, front),
                                         info(4, rear), info(5, rear.offsetBy(dx: 1510, dy: 0))], ownPID: 999)
        precondition(list.map(\.id) == [3,4,5])
        let local = WindowGeometry.local(list, frame: left)
        precondition(local.count == 2 && local[0].frame.minX == 180 && local[0].frame.maxY == 695)
        precondition(local[0].blockers.isEmpty && local[1].blockers == [local[0].frame])
        let field = SnowSimulation(width: 1280, height: 800, snowfall: .steady)
        field.updateWindows(local, interval: 0.1)
        let bed = field.snowBeds.last!
        precondition(!bed.visible[bed.index(at: 270)!] && bed.visible[bed.index(at: 510)!])
    }

    private static func scene() {
        let field = SnowSimulation(width: 860, height: 580, snowfall: .heavy, seed: 77)
        field.primingSnow()
        let window = WindowSurface(id: 1, frame: CGRect(x: 70, y: 100, width: 640, height: 150))
        field.updateWindows([window], interval: 0.1)
        let scene = SnowScene(size: CGSize(width: 860, height: 580), scale: 2)
        scene.display(field)
        let bank = scene.root.sublayers![0]
        let sky = scene.root.sublayers![1]
        precondition(bank.sublayers!.count == 2 && sky.sublayers!.count == field.spriteCount)
        let strip = bank.sublayers!.first { $0.frame.minY > 0 }!
        precondition(strip.contents != nil && abs(strip.frame.minX - 84) < 0.01)
        let first = sky.sublayers![0]
        let initial = first.position
        field.updateWindows([window.shifted(by: 80)], interval: 1/30)
        field.step(dt: 1/30, cursor: XY(-100, -100))
        scene.display(field)
        precondition(strip.frame.minX == 164 && first.position != initial)
        precondition(sky.sublayers!.filter { !$0.isHidden }.count == field.spriteCount)
        field.resetWindows()
        field.clear()
        scene.display(field)
        precondition(bank.sublayers!.count == 1 && bank.sublayers![0].contents == nil)
        precondition(sky.sublayers!.allSatisfy { $0.isHidden })
    }

    @MainActor private static func greeting() {
        let sim = SnowSimulation(width: 720, height: 420, snowfall: .off)
        let workshop = SnowWorkshop(sim)
        let view = SculptureView(frame: CGRect(x: 0, y: 0, width: 720, height: 420), workshop: workshop)
        let figure = workshop.quick(true)
        let far = XY(-200, -200)
        func render(_ location: XY, frames: Int = 1) -> CGImage {
            for _ in 0..<frames { view.present(1/48, cursor: location) }
            let stamp = view.layer!.sublayers!.first { $0.contents != nil }!
            return stamp.contents as! CGImage
        }
        let born = render(far)
        let wave = render(far, frames: 22)
        let rest = render(far, frames: 55)
        precondition(born !== wave && rest !== wave && render(far) === rest)
        let head = figure.base + XY(0, figure.centers[2])
        precondition(render(head) !== rest)
        sim.reduceMotion = true
        let still = render(far)
        precondition(render(head, frames: 220) === still)
        view.stop()
        precondition(!sim.shaping)
    }
}
