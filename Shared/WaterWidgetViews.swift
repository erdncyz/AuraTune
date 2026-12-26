import SwiftUI

extension Color {
    /// A fixed colour from a 0xRRGGBB value.
    nonisolated init(rgb value: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: alpha
        )
    }
}

// MARK: - Art

nonisolated struct WaveShape: Shape {
    /// Height of the surface, from 0 (empty) to 1 (full).
    var level: Double
    var phase: Double
    var amplitude: Double = 0.03

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let surface = rect.maxY - rect.height * level
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...48 {
            let x = Double(step) / 48
            let y = surface + sin((x * 1.25 + phase) * 2 * .pi) * rect.height * amplitude
            path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Deep water that rises with the day's progress.
struct WaterWidgetArt: View {
    let progress: Double

    var body: some View {
        let level = 0.20 + 0.62 * min(max(progress, 0), 1)

        ZStack {
            LinearGradient(
                colors: [Color(rgb: 0x0C3850), Color(rgb: 0x071B2B)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(rgb: 0x3FA9C9, alpha: 0.50), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 190
            )
            WaveShape(level: level + 0.05, phase: 0.45, amplitude: 0.035)
                .fill(Color(rgb: 0x2E9DB8, alpha: 0.38))
            WaveShape(level: level, phase: 0.05)
                .fill(LinearGradient(
                    colors: [Color(rgb: 0x1A8AA8), Color(rgb: 0x0F4F8C)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            WaveShape(level: level - 0.10, phase: 0.70, amplitude: 0.025)
                .fill(Color(rgb: 0x0B3F78, alpha: 0.45))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Content

struct WaterWidgetValues {
    var state: WaterWidgetState
    var millilitres: Int
    var canAdd: Bool
    var date: Date

    init(state: WaterWidgetState, log: WidgetWaterLog, date: Date) {
        self.state = state
        self.date = date
        millilitres = state.millilitres(on: date, log: log)
        canAdd = state.canAdd(on: date, log: log)
    }

    var isEnglish: Bool { state.isEnglish }
    var container: WaterContainer { state.container }
    var goal: Int { max(1, state.goalMillilitres) }
    var progress: Double { min(Double(millilitres) / Double(goal), 1) }
    var isDone: Bool { millilitres >= goal }
    private var locale: Locale { Locale(identifier: isEnglish ? "en_US" : "tr_TR") }

    func litres(_ millilitres: Int) -> String {
        WaterContainer.litres(millilitres, isEnglish: isEnglish)
    }

    var title: String { isEnglish ? "Water" : "Su" }
    /// Whole glasses for the classic glass, litres for a bottle.
    var countText: String {
        guard container.isPlainGlass else { return "\(litres(millilitres)) / \(litres(goal)) L" }
        let glasses = millilitres / container.millilitres
        let all = container.count(for: goal)
        return isEnglish ? "\(glasses) of \(all) glasses" : "\(glasses) / \(all) bardak"
    }
    var statusText: String {
        if isDone { return isEnglish ? "Goal reached" : "Hedef tamam" }
        let left = container.counted(container.count(for: goal - millilitres), isEnglish: isEnglish)
        return isEnglish ? "\(left) to go" : "\(left) kaldı"
    }
    var nextText: String? {
        guard !isDone, let next = state.nextReminder(after: date) else { return nil }
        let time = next.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
        return isEnglish ? "Next \(time)" : "Sıradaki \(time)"
    }
    /// What one tap adds: "750 ml".
    var addTitle: String { container.amountText(isEnglish: isEnglish) }
    var addLabel: String { isEnglish ? "Add \(addTitle)" : "\(addTitle) ekle" }
}

/// `add` wraps the button's face: a real button on the widget, nothing in a preview.
struct WaterWidgetSmall<Add: View>: View {
    let values: WaterWidgetValues
    @ViewBuilder let add: (WaterAddFace) -> Add

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                WaterWidgetHeading(values: values)
                Spacer(minLength: 4)
                WaterWidgetFigure(values: values, size: 36, isStacked: true)
                Text(values.statusText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                WaterContainerArt(style: values.container.style, level: values.progress)
                    .frame(maxWidth: 46, maxHeight: .infinity)
                add(WaterAddFace(values: values, showsTitle: false))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WaterWidgetMedium<Add: View>: View {
    let values: WaterWidgetValues
    @ViewBuilder let add: (WaterAddFace) -> Add

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                WaterWidgetHeading(values: values)
                Spacer(minLength: 4)
                WaterWidgetFigure(values: values, size: 44)
                Text(values.statusText)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(values.nextText ?? values.container.style.name(isEnglish: values.isEnglish))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 10) {
                WaterContainerRow(container: values.container, millilitres: values.millilitres, goal: values.goal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                add(WaterAddFace(values: values, showsTitle: true))
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WaterWidgetHeading: View {
    let values: WaterWidgetValues

    var body: some View {
        Label(values.title, systemImage: values.isDone ? "checkmark.seal.fill" : "drop.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(rgb: 0xB9F3FA))
    }
}

struct WaterWidgetFigure: View {
    let values: WaterWidgetValues
    let size: CGFloat
    var isStacked = false

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: -2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 3))

        layout {
            Text(values.litres(values.millilitres))
                .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
            Text(verbatim: "/ \(values.litres(values.goal)) L")
                .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(values.litres(values.millilitres)) / \(values.litres(values.goal)) L")
    }
}

struct WaterAddFace: View {
    let values: WaterWidgetValues
    let showsTitle: Bool

    var body: some View {
        Group {
            if showsTitle {
                Label(values.addTitle, systemImage: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .padding(.horizontal, 8)
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 38, height: 38)
            }
        }
        .foregroundStyle(Color(rgb: 0x0B3A5C))
        .background(.white, in: Capsule())
        .opacity(values.canAdd ? 1 : 0.5)
        .accessibilityLabel(values.addLabel)
    }
}
