import SwiftUI

struct WinterView: View {
    @ObservedObject var winter = WinterController.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) {
                    card("Снегопад", icon: "snowflake", isOn: $winter.snowfall,
                         text: "Снежинки падают поверх всех окон. Клики проходят сквозь снег.") {
                        sliderRow("Интенсивность", value: $winter.intensity, range: 0.05...1,
                                  label: "\(Int(winter.intensity * 100))%")
                        sliderRow("Ветер", value: $winter.wind, range: -1...1,
                                  label: winter.wind < -0.05 ? "← \(Int(-winter.wind * 100))" :
                                         winter.wind > 0.05 ? "\(Int(winter.wind * 100)) →" : "штиль")
                        Toggle("Крупные снежинки-кристаллы", isOn: $winter.bigFlakes)
                    }
                    card("Сугробы на окнах", icon: "macwindow", isOn: $winter.drifts,
                         text: "Снег постепенно копится на верхних краях окон и виджетов. Сдвиньте окно — снег осыпется.") {
                        sliderRow("Скорость накопления", value: $winter.growthSpeed, range: 0.2...4,
                                  label: String(format: "×%.1f", winter.growthSpeed))
                        Button { winter.shakeOff() } label: {
                            Label("Стряхнуть весь снег", systemImage: "wind")
                        }
                    }
                    card("Снег на Доке", icon: "dock.rectangle", isOn: $winter.dock,
                         text: "Сугроб на верхнем крае Дока. Работает, когда Док внизу и не скрывается.") { EmptyView() }
                    card("Сосульки", icon: "drop.fill", isOn: $winter.icicles,
                         text: "Свисают с подросших сугробов на окнах и Доке.") { EmptyView() }
                    card("Гирлянда", icon: "lightbulb.fill", isOn: $winter.garland,
                         text: "Мигающие огоньки вдоль нижнего края меню-бара на всех мониторах.") { EmptyView() }
                }
                .disabled(!winter.enabled)
                .opacity(winter.enabled ? 1 : 0.55)
            }
            .padding(28)
        }
        .navigationTitle("Зима")
    }

    private var hero: some View {
        ZStack(alignment: .leading) {
            LinearGradient(colors: [Color(red: 0.06, green: 0.12, blue: 0.30), Color(red: 0.18, green: 0.35, blue: 0.62),
                                    Color(red: 0.55, green: 0.72, blue: 0.92)],
                           startPoint: .top, endPoint: .bottom)
            SnowPreview(density: winter.enabled ? winter.intensity : 0.25, wind: winter.wind)
            VStack(alignment: .leading, spacing: 10) {
                Text("❄️ Зимний режим")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("Снег на экране, сугробы на окнах и Доке, сосульки и новогодняя гирлянда.")
                    .opacity(0.9)
                Toggle(isOn: $winter.enabled) {
                    Text(winter.enabled ? "Включено" : "Выключено").fontWeight(.semibold)
                }
                .toggleStyle(.switch)
                .controlSize(.large)
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            .padding(30)
        }
        .frame(height: 210)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func card<C: View>(_ title: String, icon: String, isOn: Binding<Bool>, text: String,
                               @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.cyan)
                    .frame(width: 34, height: 34)
                    .background(.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(title).font(.headline)
                Spacer()
                Toggle("", isOn: isOn).toggleStyle(.switch).labelsHidden()
            }
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            content()
                .disabled(!isOn.wrappedValue)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.07)))
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, label: String) -> some View {
        HStack {
            Text(title).frame(width: 150, alignment: .leading)
            Slider(value: value, in: range)
            Text(label).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
        }
    }
}

/// Lightweight SwiftUI snowfall for the hero banner.
struct SnowPreview: View {
    var density: Double
    var wind: Double

    private struct Flake { let x, speed, size, phase: Double }
    private let flakes: [Flake] = (0..<140).map { _ in
        Flake(x: .random(in: 0...1), speed: .random(in: 0.05...0.16), size: .random(in: 1.5...4.5), phase: .random(in: 0...1))
    }

    var body: some View {
        TimelineView(.animation) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let count = Int(Double(flakes.count) * max(0.15, density))
                for f in flakes.prefix(count) {
                    let y = (f.phase + t * f.speed).truncatingRemainder(dividingBy: 1)
                    var x = f.x + wind * 0.15 * y + 0.01 * sin(t * 1.3 + f.phase * 10)
                    x = x - floor(x)
                    let r = CGRect(x: x * size.width, y: y * size.height, width: f.size, height: f.size)
                    g.fill(Path(ellipseIn: r), with: .color(.white.opacity(0.5 + f.size / 10)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
