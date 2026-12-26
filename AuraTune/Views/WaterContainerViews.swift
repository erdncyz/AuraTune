import SwiftUI

// MARK: - Living bottle

/// The chosen container with a surface that swells gently.
struct LiveWaterContainer: View {
    let style: WaterContainer.Style
    let level: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            WaterContainerArt(
                style: style,
                level: level,
                phase: reduceMotion ? 0.1 : (context.date.timeIntervalSinceReferenceDate / 4)
                    .truncatingRemainder(dividingBy: 1)
            )
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
    }
}

// MARK: - Picker

/// Chooses what one tap logs: how the bottle looks and how much it holds.
struct WaterContainerSheet: View {
    let isEnglish: Bool
    let goalMillilitres: Int
    let current: WaterContainer
    let onChoose: (WaterContainer) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: WaterContainer

    private let presets = [250, 330, 500, 750, 1000, 1500, 2000]

    init(
        isEnglish: Bool,
        goalMillilitres: Int,
        current: WaterContainer,
        onChoose: @escaping (WaterContainer) -> Void
    ) {
        self.isEnglish = isEnglish
        self.goalMillilitres = goalMillilitres
        self.current = current
        self.onChoose = onChoose
        _draft = State(initialValue: current)
    }

    var body: some View {
        AuraSheet(
            eyebrow: isEnglish ? "Water" : "Su",
            title: isEnglish ? "Choose your bottle" : "Şişeni seç",
            subtitle: isEnglish
                ? "Each time you finish it, one tap adds all of it."
                : "Her bitirdiğinde tek dokunuşla tamamı eklenir.",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            preview
            stylePicker
            amountPicker
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AuraBottomBar {
                Button {
                    AuraHaptics.success()
                    onChoose(draft)
                    dismiss()
                } label: {
                    Text(isEnglish ? "Use this one" : "Bunu kullan")
                }
                .buttonStyle(AuraPrimaryButtonStyle(tint: .auraWater))
            }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: - Preview

    private var preview: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 14))
            : AnyLayout(HStackLayout(spacing: 20))

        return layout {
            LiveWaterContainer(style: draft.style, level: 1)
                .frame(width: 104, height: 132)
                .id(draft.style)
                .transition(.scale(scale: 0.85).combined(with: .opacity))

            VStack(alignment: .leading, spacing: 4) {
                Text(draft.style.name(isEnglish: isEnglish))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.86))
                Text(draft.amountText(isEnglish: isEnglish))
                    .font(.auraNumeral(.largeTitle))
                    .contentTransition(.numericText())
                Text(goalText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                AuraBackdrop(palette: .ocean)
                AuraLegibilityScrim()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous))
    }

    private var goalText: String {
        let count = draft.counted(draft.count(for: goalMillilitres), isEnglish: isEnglish)
        let goal = WaterContainer.litres(goalMillilitres, isEnglish: isEnglish)
        return isEnglish ? "\(count) for your \(goal) L goal" : "\(goal) L hedefin için \(count)"
    }

    // MARK: - Style

    private var stylePicker: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? 2 : 3

        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns),
            spacing: 10
        ) {
            ForEach(WaterContainer.Style.allCases, content: styleTile)
        }
    }

    private func styleTile(_ style: WaterContainer.Style) -> some View {
        let isSelected = draft.style == style
        let shape = RoundedRectangle(cornerRadius: AuraLayout.tileRadius, style: .continuous)

        return Button {
            guard !isSelected else { return }
            AuraHaptics.select()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.8)) {
                draft = style == current.style
                    ? current
                    : WaterContainer(style: style, millilitres: style.usualMillilitres)
            }
        } label: {
            VStack(spacing: 10) {
                WaterContainerArt(style: style, level: isSelected ? 1 : 0.55)
                    .frame(height: 64)
                Text(style.name(isEnglish: isEnglish))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: isSelected
                        ? [Color(rgb: 0x14607F), Color(rgb: 0x0C3850)]
                        : [Color(rgb: 0x1C4258), Color(rgb: 0x12293A)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: shape
            )
            .overlay {
                shape.strokeBorder(isSelected ? Color(rgb: 0x4DD6E6) : .white.opacity(0.08), lineWidth: isSelected ? 3 : 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(AuraPressStyle(scale: 0.95))
        .accessibilityLabel(style.name(isEnglish: isEnglish))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Amount

    private var amountPicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraFieldLabel(text: isEnglish ? "How much does it hold?" : "Ne kadar su alıyor?")

            HStack(spacing: 12) {
                AuraIconButton(systemName: "minus", label: isEnglish ? "Less" : "Azalt") { move(by: -1) }
                    .disabled(draft.millilitres <= WaterContainer.range.lowerBound)
                Text(draft.amountText(isEnglish: isEnglish))
                    .font(.auraNumeral(.title2))
                    .foregroundStyle(Color.auraInk)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                AuraIconButton(systemName: "plus", label: isEnglish ? "More" : "Artır") { move(by: 1) }
                    .disabled(draft.millilitres >= WaterContainer.range.upperBound)
            }

            Slider(
                value: Binding(
                    get: { Double(draft.millilitres) },
                    set: { draft.millilitres = Int($0.rounded()) }
                ),
                in: Double(WaterContainer.range.lowerBound)...Double(WaterContainer.range.upperBound),
                step: Double(WaterContainer.step)
            )
            .tint(.auraWater)
            .accessibilityLabel(isEnglish ? "Amount" : "Miktar")
            .accessibilityValue(draft.amountText(isEnglish: isEnglish))

            AuraFlowLayout(spacing: 8) {
                ForEach(presets, id: \.self) { amount in
                    AuraChip(
                        title: WaterContainer.amountText(amount, isEnglish: isEnglish),
                        isSelected: draft.millilitres == amount,
                        tint: .auraWater
                    ) {
                        AuraHaptics.select()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { draft.millilitres = amount }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    /// To the next full step, also from an amount in between, such as 330 ml.
    private func move(by direction: Int) {
        let step = WaterContainer.step
        let amount = draft.millilitres
        let next = direction > 0 ? (amount / step + 1) * step : (amount - 1) / step * step
        AuraHaptics.tap()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            draft.millilitres = min(max(next, WaterContainer.range.lowerBound), WaterContainer.range.upperBound)
        }
    }
}
