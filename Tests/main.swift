import AppKit

DriftTests.run()
WorkshopTests.run()
MainActor.assumeIsolated { OverlayTests.run() }

precondition(MemoryLayout<Sprite>.stride == 32 && MemoryLayout<Uniforms>.stride == 80)
precondition(SculptureView.wantsSculpting(.option))
precondition(!SculptureView.wantsSculpting([]))
precondition(!SculptureView.wantsSculpting([.command, .option]))
for count in 1...3 {
    for variant in 0..<6 {
        let art = SculptureArt.render(radii: Array([24, 18, 14].prefix(count)), variant: variant, scale: 2)
        precondition(art.anchor.x * 2 < CGFloat(art.image.width))
        precondition(art.anchor.y > 0 && art.image.height >= 96)
    }
}
print("Проверены жесты, формат буферов и отрисовка 18 комбинаций.")
if let device = MTLCreateSystemDefaultDevice() {
    let sim = SnowSimulation(width: 800, height: 500, snowfall: .steady)
    let _ = try Renderer(device: device, pixelFormat: .bgra8Unorm, simulation: sim)
    print("Конвейер Metal создан.")
} else {
    print("Нет доступа к устройству Metal. Проверка графического конвейера пропущена.")
}
