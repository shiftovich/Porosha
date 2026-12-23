import AppKit

WeatherTests.run()
print("Проверены погода, осыпание, накопление снега и текстуры.")
WorkshopTests.run()
MainActor.assumeIsolated {
    OverlayTests.run()
    IntegrationTests.run()
}
print("Все проверки прошли.")
