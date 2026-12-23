import SwiftUI

final class SnowSettings: ObservableObject {
    @Published var paused = false
    @Published var fullScreen = false
    @Published var intensity: Snowfall {
        didSet { defaults.set(intensity.rawValue, forKey: "intensity") }
    }
    @Published var thaws: Bool {
        didSet { defaults.set(thaws, forKey: "thaws") }
    }
    @Published var onWindows: Bool {
        didSet { defaults.set(onWindows, forKey: "onWindows") }
    }
    @Published var wind: Double {
        didSet { defaults.set(wind, forKey: "wind") }
    }

    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let level = Snowfall(rawValue: defaults.string(forKey: "intensity") ?? "") ?? .steady
        intensity = level == .off ? .steady : level
        thaws = defaults.object(forKey: "thaws") as? Bool ?? true
        onWindows = defaults.object(forKey: "onWindows") as? Bool ?? true
        wind = max(-1, min(1, defaults.double(forKey: "wind")))
    }
}

struct SnowControls: View {
    @ObservedObject var settings: SnowSettings
    let makeBall: () -> Void
    let makeSnowman: () -> Void
    let clear: () -> Void
    let quit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 10) {
                    creationButton("Скатать снежок", isSnowman: false, action: makeBall)
                    creationButton("Слепить снеговика", isSnowman: true, action: makeSnowman)
                }
                .disabled(settings.paused || settings.fullScreen)
                Group {
                    if settings.fullScreen {
                        Text("Снег скрыт в полноэкранном режиме. Вернись на рабочий стол, чтобы слепить снежок или снеговика.")
                    } else {
                        Text("Зажми **⌥** и тяни по сугробу или перетаскивай фигуры. Поставь три снежка друг на друга, и получится снеговик.")
                            .accessibilityLabel("Зажми Option и тяни по сугробу или перетаскивай фигуры. Поставь три снежка друг на друга, и получится снеговик.")
                            .help("Дождись пунктирного кружка под указателем и начни тянуть.")
                    }
                }
                .font(.callout)
                .lineSpacing(2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 14)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Сила снегопада").fontWeight(.medium)
                    intensityPicker
                }
                HStack(spacing: 10) {
                    Text("Ветер")
                    Image(systemName: "arrow.left").foregroundStyle(.secondary)
                    Slider(value: $settings.wind, in: -1...1, step: 0.05)
                        .controlSize(.small)
                        .accessibilityLabel("Направление и сила ветра")
                        .accessibilityValue(windLabel)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    Button { settings.wind = 0 } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.plain)
                    .disabled(abs(settings.wind) < 0.001)
                    .help("Вернуть лёгкий переменный ветер")
                    .accessibilityLabel("Сбросить ветер")
                }
                Toggle("Снег на окнах", isOn: $settings.onWindows)
                    .help("Снег копится на верхних краях окон и осыпается при движении.")
                Toggle("Постепенное таяние", isOn: $settings.thaws)
                    .help("Сугробы понемногу тают.")
            }
            .toggleStyle(SnowSwitchStyle())
            .padding(.horizontal, 17)
            .padding(.vertical, 14)
            Divider()
            HStack {
                Button(action: clear) {
                    Label("Очистить", systemImage: "wind")
                }
                .help("Убрать снег и все фигуры. Для одной фигуры зажми ⌥ и кликни по ней правой кнопкой мыши.")
                Spacer()
                Button("Выйти", action: quit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 344)
        .fixedSize(horizontal: true, vertical: true)
    }

    private var windLabel: String {
        let strength = Int((abs(settings.wind) * 100).rounded())
        if strength == 0 { return "Переменный" }
        return (settings.wind < 0 ? "Влево " : "Вправо ") + String(strength) + "%"
    }

    private var header: some View {
        ZStack(alignment: .leading) {
            WinterScene()
                .overlay(alignment: .bottomLeading) {
                    SnowMiniature(snowman: true)
                        .frame(width: 58, height: 58)
                        .padding(.leading, 154)
                        .padding(.bottom, 5)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Пороша")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Button { settings.paused.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: settings.paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(settings.paused ? "Продолжить" : "Пауза")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 27)
                    .background(.white.opacity(0.15), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.38)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(settings.paused ? "Снова показать снег" : "Приостановить и скрыть снег")
            }
            .foregroundStyle(.white)
            .padding(.leading, 19)
            .padding(.bottom, 15)
        }
        .frame(height: 124)
        .clipped()
    }

    private func creationButton(_ title: String, isSnowman: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                SnowMiniature(snowman: isSnowman)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(SnowButtonStyle())
    }

    private var intensityPicker: some View {
        HStack(spacing: 1) {
            ForEach(Snowfall.allCases.filter { $0 != .off }, id: \.rawValue) { snow in
                let selected = settings.intensity == snow
                Button { settings.intensity = snow } label: {
                    Text(snow.title)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.92)
                        .padding(.horizontal, 4)
                        .frame(height: 23)
                        .frame(maxWidth: .infinity)
                        .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .layoutPriority(snow == .variable ? 1 : 0)
                .fixedSize(horizontal: snow == .variable, vertical: false)
            }
        }
        .padding(2)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Сила снегопада")
    }
}

private struct SnowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        let sky = Color(red: 0.25, green: 0.65, blue: 0.95)
        let base = scheme == .dark ? 0.16 : 0.11
        configuration.label
            .background(sky.opacity(configuration.isPressed ? 0.32 : base), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(sky.opacity(0.24)))
            .opacity(enabled ? 1 : 0.48)
    }
}

private struct SnowSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack {
                configuration.label
                Spacer()
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : .secondary.opacity(0.36))
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(.white)
                            .shadow(color: .black.opacity(0.16), radius: 1, y: 1)
                            .padding(2)
                    }
                    .frame(width: 34, height: 20)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

private struct SnowMiniature: View {
    let snowman: Bool
    private static let figure = SculptureArt.render(radii: [21, 16, 12], variant: 0, scale: 2).image
    private static let ball = SculptureArt.render(radii: [19], variant: 0, scale: 2).image

    var body: some View {
        ZStack(alignment: .bottom) {
            Ellipse()
                .fill(Color(red: 0.05, green: 0.19, blue: 0.35).opacity(0.18))
                .frame(width: snowman ? 25 : 32, height: 5)
            Image(decorative: snowman ? Self.figure : Self.ball, scale: 2)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        }
    }
}

private struct WinterScene: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 320, y: size.height / 126)
            func tint(_ rgb: Int) -> Color {
                Color(red: Double(rgb >> 16) / 255,
                      green: Double((rgb >> 8) & 255) / 255,
                      blue: Double(rgb & 255) / 255)
            }
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
                Path(CGRect(x: x, y: y, width: w, height: h))
            }
            func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
                ctx.fill(rect(x-r, y-r, r*2, r*2), with: .radialGradient(
                    Gradient(colors: [color, color.opacity(0)]), center: p(x,y),
                    startRadius: 0, endRadius: r))
            }
            func gradient(_ path: Path, _ from: CGPoint, _ to: CGPoint, _ colors: [Color]) {
                ctx.fill(path, with: .linearGradient(Gradient(colors: colors),
                                                    startPoint: from, endPoint: to))
            }
            func hill(_ path: Path, _ top: CGFloat, _ bottom: CGFloat, _ a: Int, _ b: Int) {
                var ridge = path
                ridge.addLine(to: p(320,130))
                ridge.addLine(to: p(0,130))
                ridge.closeSubpath()
                gradient(ridge, p(0,top), p(0,bottom), [tint(a), tint(b)])
            }
            func fir(_ x: CGFloat, _ base: CGFloat, _ height: CGFloat, _ color: Int) {
                var pine = Path()
                for n in 0..<4 {
                    let w = height * (0.105 + 0.05 * CGFloat(n))
                    let y = base - height * (0.58 - 0.18 * CGFloat(n))
                    pine.move(to: p(x, y-height*0.42))
                    pine.addQuadCurve(to: p(x-w, y), control: p(x-w*0.46, y-height*0.08))
                    pine.addQuadCurve(to: p(x+w, y), control: p(x,y+height*0.05))
                    pine.addQuadCurve(to: p(x, y-height*0.42), control: p(x+w*0.46,y-height*0.08))
                    pine.closeSubpath()
                }
                ctx.fill(pine, with: .color(tint(color)))
            }
            gradient(rect(0,0,320,126), p(130,0), p(165,110),
                     [tint(0x072752), tint(0x11629a), tint(0x60cbdc)])
            glow(238,82,112,tint(0x55ffef).opacity(0.6))
            gradient(rect(0,0,180,126), p(0,50), p(180,50),
                     [tint(0x071f42).opacity(0.74), tint(0x071f42).opacity(0)])

            var ridge = Path()
            ridge.move(to: p(0,110))
            ridge.addCurve(to: p(166,56), control1: p(159,124), control2: p(142,54))
            ridge.addCurve(to: p(320,41), control1: p(224,60), control2: p(234,101))
            hill(ridge,54,104,0x56b9d2,0xb6edf4)
            for i in 0..<30 {
                let x = CGFloat(97 + i*8)
                fir(x, 111 - (x-95)*0.08, CGFloat(20 + (i*23)%21), 0x247d9e)
            }
            fir(158,106,52,0x0e537e)
            fir(175,103,43,0x09496f)
            fir(277,98,48,0x0a5573)
            fir(299,102,70,0x0a4264)
            fir(320,105,53,0x082f53)

            // The snowbound cabin, its lit window and the light reflected on the bank.
            ctx.fill(rect(196,75,55,29), with: .color(tint(0x0a3555)))
            ctx.fill(rect(200,58,7,16), with: .color(tint(0x112f4e)))
            ctx.fill(rect(199,57,9,3), with: .color(.white))
            var roof = Path()
            roof.addLines([p(189,78),p(206,60),p(233,55),p(251,78)])
            roof.closeSubpath()
            gradient(roof,p(210,58),p(211,78),[.white,tint(0x91d4ff)])
            var wall = Path()
            wall.addLines([p(213,102),p(213,77),p(233,55),p(253,77),p(253,102)])
            wall.closeSubpath()
            ctx.fill(wall, with: .color(tint(0x112740)))
            var eaves = Path()
            eaves.addLines([p(209,79),p(233,55),p(257,79)])
            ctx.stroke(eaves, with: .color(tint(0xb7e9ff)),
                       style: StrokeStyle(lineWidth: 7,lineCap: .round,lineJoin: .round))
            ctx.stroke(eaves.offsetBy(dx: 0, dy: -1.5), with: .color(.white),
                       style: StrokeStyle(lineWidth: 5,lineCap: .round,lineJoin: .round))
            glow(233,85,25,tint(0xff8a42).opacity(0.62))
            for x: CGFloat in [226,234] {
                for y: CGFloat in [77,85] {
                    ctx.fill(rect(x,y,6,6), with: .color(tint(y == 77 ? 0xffefad : 0xffba64)))
                }
            }
            ctx.fill(rect(199,84,6,6), with: .color(tint(0xffcd86)))
            ridge = Path()
            ridge.move(to: p(0,110))
            ridge.addCurve(to: p(320,88), control1: p(112,126), control2: p(196,90))
            hill(ridge,94,126,0xf4ffff,0x7cb2e1)
            glow(234,99,16,tint(0xffcb6a).opacity(0.52))
            fir(286,112,45,0x062c51)
            fir(313,120,62,0x09213f)
            ridge = Path()
            ridge.move(to: p(0,100))
            ridge.addCurve(to: p(320,126), control1: p(114,88), control2: p(190,137))
            hill(ridge,97,130,0xe9fbff,0x8dc4f1)
            ridge = Path()
            ridge.move(to: p(0,127))
            ridge.addCurve(to: p(320,106), control1: p(166,146), control2: p(240,104))
            hill(ridge,107,130,0xffffff,0xb5e5ff)

            for (x,y,r): (CGFloat,CGFloat,CGFloat) in [(257,25,8),(274,35,3.5)] {
                let gold = tint(0xffedbe)
                glow(x,y,r*3.7,gold.opacity(0.4))
                var star = Path()
                star.move(to: p(x,y-r))
                for edge in [p(x+r,y),p(x,y+r),p(x-r,y),p(x,y-r)] {
                    star.addQuadCurve(to: edge, control: p(x,y))
                }
                ctx.fill(star, with: .color(gold))
            }
            // Stable positions avoid flicker when changing a slider.
            for i in 0..<58 {
                let x = CGFloat((i*83+15)%320)
                let y = CGFloat((i*i*7+i*29+5)%102)
                if x < 140 && y > 12 && y < 92 { continue }
                let r = 0.5 + CGFloat(i%6) * 0.2
                let dot = Path(ellipseIn: CGRect(x:x-r, y:y-r, width:r*2, height:r*2))
                ctx.fill(dot, with: .color(.white.opacity(0.55+0.1*Double(i%5))))
            }
        }
    }
}
