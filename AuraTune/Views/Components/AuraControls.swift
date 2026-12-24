import SwiftUI

// MARK: - Buttons

private extension View {
    /// Room for a button's label: one line at its natural size, or two centred
    /// lines when large text or a long translation needs them.
    func auraButtonLabel(horizontal: CGFloat, minHeight: CGFloat) -> some View {
        lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, horizontal)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: minHeight)
    }
}

/// The single high-emphasis action of a section. Uses the sunrise gradient
/// unless a feature tint (water, medicine, success…) is passed.
struct AuraPrimaryButtonStyle: ButtonStyle {
    var tint: Color? = nil
    /// Use a smaller value for actions inside compact cards.
    var height: CGFloat = AuraLayout.controlHeight

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed

        configuration.label
            .font(height < 50 ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(labelColor)
            .auraButtonLabel(horizontal: height < 50 ? 16 : 22, minHeight: height)
            .background { fill }
            .clipShape(Capsule())
            .shadow(
                color: isEnabled ? glow.opacity(pressed ? 0.12 : 0.30) : .clear,
                radius: pressed ? 4 : 14,
                y: pressed ? 2 : 8
            )
            .scaleEffect(pressed ? 0.975 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: pressed)
    }

    private var labelColor: Color {
        guard isEnabled else { return .auraInkFaint }
        return tint?.auraReadableLabel(in: colorScheme) ?? .white
    }

    private var glow: Color { tint ?? Color(rgb: 0xE8502F) }

    @ViewBuilder private var fill: some View {
        if !isEnabled {
            Color.auraFill
        } else if let tint {
            tint
        } else {
            Rectangle().fill(.auraSunrise)
        }
    }
}

/// A supporting action next to or below a primary one.
struct AuraSecondaryButtonStyle: ButtonStyle {
    var tint: Color? = nil
    /// Use a smaller value for actions inside compact cards.
    var height: CGFloat = AuraLayout.controlHeight

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    private var labelColor: Color {
        guard isEnabled else { return .auraInkFaint }
        return tint?.auraTintedLabel(in: colorScheme) ?? .auraAccentText
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(height < 50 ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(labelColor)
            .auraButtonLabel(horizontal: height < 50 ? 16 : 22, minHeight: height)
            .background(isEnabled ? (tint?.opacity(0.14) ?? Color.auraAccentSoft) : Color.auraFill)
            .clipShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// The call to action on top of a vivid aura (hero cards, result sheets).
struct AuraOnAuraButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color(rgb: 0x15141A).opacity(isEnabled ? 1 : 0.45))
            .auraButtonLabel(horizontal: 22, minHeight: AuraLayout.controlHeight)
            .background(Color.white.opacity(isEnabled ? 1 : 0.6))
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Gives any tappable surface the same soft press response.
struct AuraPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// A round icon button with a 44 pt target.
struct AuraIconButton: View {
    enum Style {
        /// Frosted white, for vivid aura backgrounds.
        case onAura
        /// Neutral fill, for cards and the canvas.
        case soft
        /// Icon only.
        case plain
    }

    let systemName: String
    let label: String
    var style: Style = .soft
    var tint: Color? = nil
    var size: CGFloat = AuraLayout.minTap
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background(background, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.9))
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private var foreground: Color {
        if let tint { return tint }
        return style == .onAura ? .white : .auraInk
    }

    private var background: Color {
        switch style {
        case .onAura: return Color.white.opacity(0.18)
        case .soft: return .auraFill
        case .plain: return .clear
        }
    }
}

// MARK: - Chips

/// A selectable capsule for genres, intervals and other multiple choices.
struct AuraChip: View {
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    var tint: Color = .auraInk
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .transition(.scale.combined(with: .opacity))
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? tint.auraReadableLabel(in: colorScheme) : Color.auraInk)
            .padding(.horizontal, 15)
            .frame(minHeight: AuraLayout.minTap)
            .background(isSelected ? tint : Color.auraFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(AuraPressStyle(scale: 0.94))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Lays chips out in rows that wrap, each at its natural width.
nonisolated struct AuraFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: bounds.minY + row.y),
                    proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
                )
                x += min(size.width, bounds.width) + spacing
            }
        }
    }

    nonisolated private struct Row {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let itemWidth = min(size.width, width)
            let needed = current.indices.isEmpty ? itemWidth : current.width + spacing + itemWidth

            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
                current.indices = [index]
                current.width = itemWidth
                current.height = size.height
            } else {
                current.indices.append(index)
                current.width = needed
                current.height = max(current.height, size.height)
            }
        }

        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Segmented control

struct AuraSegment<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var systemImage: String? = nil
    var count: Int? = nil

    var id: Value { value }
}

/// A capsule switch with a sliding thumb.
struct AuraSegmentedControl<Value: Hashable>: View {
    @Binding var selection: Value
    let segments: [AuraSegment<Value>]
    var tint: Color = .auraInk

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 4) {
            ForEach(segments) { segment in
                let isSelected = segment.value == selection

                Button {
                    guard !isSelected else { return }
                    AuraHaptics.select()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        selection = segment.value
                    }
                } label: {
                    HStack(spacing: 6) {
                        // At accessibility sizes the words need all the room.
                        if let systemImage = segment.systemImage, !dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: systemImage)
                                .font(.footnote.weight(.semibold))
                        }
                        Text(segment.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.55 : 0.75)
                        if let count = segment.count {
                            Text("\(count)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.auraInk.opacity(isSelected ? 0.08 : 0.06), in: Capsule())
                        }
                    }
                    .foregroundStyle(isSelected ? tint : Color.auraInkSoft)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.auraRaised)
                                .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
                                .matchedGeometryEffect(id: "thumb", in: thumb)
                        }
                    }
                    // Reaches into the track, for a 44 pt target.
                    .contentShape(Rectangle().inset(by: -2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.auraFill, in: Capsule())
    }
}

// MARK: - Surfaces

private struct AuraCardModifier: ViewModifier {
    let padding: CGFloat
    let radius: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            // The shadow belongs to the card alone. On the whole view it would
            // also fall under everything inside.
            .background(
                Color.auraCard.shadow(.drop(
                    color: .black.opacity(colorScheme == .dark ? 0 : 0.06),
                    radius: 18,
                    y: 8
                )),
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.auraHairline, lineWidth: colorScheme == .dark ? 1 : 0.5)
            }
    }
}

extension View {
    /// The standard elevated surface for grouped content.
    func auraCard(
        padding: CGFloat = AuraLayout.cardPadding,
        radius: CGFloat = AuraLayout.cardRadius
    ) -> some View {
        modifier(AuraCardModifier(padding: padding, radius: radius))
    }

    /// A recessed tile inside a card.
    func auraTile(padding: CGFloat = 14, radius: CGFloat = AuraLayout.tileRadius) -> some View {
        self.padding(padding)
            .background(Color.auraFill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// A hairline that lines up with row text when given a leading inset.
struct AuraDivider: View {
    var leading: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color.auraHairline)
            .frame(height: 1)
            .padding(.leading, leading)
            .accessibilityHidden(true)
    }
}

/// A tinted, rounded-square icon used at the start of rows and cards.
struct AuraIconTile: View {
    let systemName: String
    var tint: Color = .auraAccent
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A small capsule label for counts, sources and states.
struct AuraBadge: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = .auraInkSoft
    var filled: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
        }
        .foregroundStyle(
            filled ? tint.auraReadableLabel(in: colorScheme) : tint.auraTintedLabel(in: colorScheme)
        )
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(filled ? tint : tint.opacity(0.14), in: Capsule())
    }
}

/// A figure with its label: counts, totals.
struct AuraStatTile: View {
    let value: String
    let label: String
    var systemImage: String? = nil
    var tint: Color = .auraAccent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let systemImage {
                // As text, every symbol takes one line, so tiles side by side
                // keep the same height whatever their symbols are.
                Text(Image(systemName: systemImage))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            Text(value)
                .font(.auraNumeral(.title3))
                .foregroundStyle(Color.auraInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.auraInkSoft)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Fills a row of fixed vertical size, so neighbours match in height.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .auraTile()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Section header

/// Eyebrow, serif title and an optional trailing action for a page section.
struct AuraSectionHeader<Trailing: View>: View {
    var eyebrow: String? = nil
    let title: String
    var subtitle: String? = nil
    var eyebrowTint: Color = .auraAccentText
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the title needs the whole width, so whatever
        // sits beside it moves to a row of its own.
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                titles
                trailing()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .bottom, spacing: 12) {
                titles
                Spacer(minLength: 0)
                trailing()
            }
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let eyebrow {
                Text(eyebrow)
                    .auraEyebrow(eyebrowTint)
            }
            Text(title)
                .font(.auraTitle2)
                .foregroundStyle(Color.auraInk)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.auraInkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension AuraSectionHeader where Trailing == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil, eyebrowTint: Color = .auraAccentText) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle, eyebrowTint: eyebrowTint) { EmptyView() }
    }
}

/// The compact "see all / refresh" action that sits beside a section title.
struct AuraSectionAction: View {
    let title: String
    var systemImage: String? = nil
    /// Puts the icon after the title, for "see all" style links.
    var iconTrailing: Bool = false
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else if let systemImage, !iconTrailing {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let systemImage, iconTrailing, !isBusy {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.bold))
                }
            }
            .foregroundStyle(Color.auraAccentText)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Color.auraAccentSoft, in: Capsule())
            // A 44 pt target around the 36 pt capsule.
            .frame(minHeight: AuraLayout.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.94))
        .padding(.vertical, -4)
        .disabled(isBusy)
    }
}

// MARK: - Inputs

private struct AuraInputModifier: ViewModifier {
    let isFocused: Bool

    @Environment(\.auraFieldScroller) private var scroller
    @Namespace private var fieldID

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.body)
            .foregroundStyle(Color.auraInk)
            .padding(.horizontal, 16)
            .frame(minHeight: AuraLayout.controlHeight)
            .background(Color.auraFill, in: RoundedRectangle(cornerRadius: AuraLayout.tileRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AuraLayout.tileRadius, style: .continuous)
                    .strokeBorder(isFocused ? Color.auraAccent : Color.clear, lineWidth: 1.5)
            }
            .animation(.easeOut(duration: 0.18), value: isFocused)
            // The identified frame is a little taller than the field, which
            // leaves some air between it and whatever it is scrolled clear of.
            .padding(.vertical, 14)
            .id(fieldID)
            .padding(.vertical, -14)
            .onChange(of: isFocused) { _, focused in
                if focused { reveal() }
            }
            .onChange(of: scroller.bottomInset) { old, new in
                // Only while something rises: the page must not move against a
                // finger that is pulling the keyboard down.
                if isFocused, new > old { reveal() }
            }
    }

    private func reveal() {
        // Once the new inset is part of the layout.
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.25)) {
                scroller.proxy?.scrollTo(fieldID)
            }
        }
    }
}

// MARK: - Keeping the focused field in view

/// What an input needs to scroll itself into view.
struct AuraFieldScroller {
    var proxy: ScrollViewProxy?
    /// Everything that covers the page from below: keyboard, tab bar, dock.
    var bottomInset: CGFloat = 0
}

private struct AuraFieldScrollerKey: EnvironmentKey {
    static let defaultValue = AuraFieldScroller()
}

extension EnvironmentValues {
    var auraFieldScroller: AuraFieldScroller {
        get { self[AuraFieldScrollerKey.self] }
        set { self[AuraFieldScrollerKey.self] = newValue }
    }
}

private struct AuraFieldScrolling: ViewModifier {
    @State private var bottomInset: CGFloat = 0

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .environment(\.auraFieldScroller, AuraFieldScroller(proxy: proxy, bottomInset: bottomInset))
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.safeAreaInsets.bottom
                } action: { inset in
                    bottomInset = inset
                }
        }
    }
}

extension View {
    /// For a scroll view with inputs. The system scrolls a focused field clear
    /// of the keyboard, but not of a button docked above the keyboard.
    func auraScrollsToFocusedField() -> some View {
        modifier(AuraFieldScrolling())
    }

    /// Styles a text field (or a row containing one) as a branded input.
    func auraInput(isFocused: Bool = false) -> some View {
        modifier(AuraInputModifier(isFocused: isFocused))
    }
}

/// A caption above an input.
struct AuraFieldLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.auraInkSoft)
    }
}

// MARK: - Rows

/// A settings-style row: icon tile, title, optional detail and trailing content.
struct AuraSettingRow<Trailing: View>: View {
    let systemImage: String
    var tint: Color = .auraAccent
    let title: String
    var subtitle: String? = nil
    /// For a wide control: at accessibility sizes it goes below the words, which
    /// would be split in the middle beside it.
    var stacksControl = false
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isStacked: Bool { stacksControl && dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))

        layout {
            heading
            trailing()
        }
        .frame(minHeight: AuraLayout.minTap)
        .contentShape(Rectangle())
    }

    private var heading: some View {
        HStack(spacing: 14) {
            // The words need the whole width at these sizes.
            if !isStacked {
                AuraIconTile(systemName: systemImage, tint: tint, size: 38)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.auraInk)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.auraInkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)
        }
    }
}

extension AuraSettingRow where Trailing == EmptyView {
    init(systemImage: String, tint: Color = .auraAccent, title: String, subtitle: String? = nil) {
        self.init(systemImage: systemImage, tint: tint, title: title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: - Feedback

/// An inline message with an optional action: errors, warnings, confirmations.
struct AuraBanner: View {
    enum Kind {
        case error
        case warning
        case success
        case info

        var tint: Color {
            switch self {
            case .error: return .auraNegative
            case .warning: return .auraCaution
            case .success: return .auraPositive
            case .info: return .auraSky
            }
        }

        var icon: String {
            switch self {
            case .error: return "exclamationmark.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .success: return "checkmark.circle.fill"
            case .info: return "info.circle.fill"
            }
        }
    }

    let kind: Kind
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: kind.icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(kind.tint)
                    .accessibilityHidden(true)

                Text(message)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.auraInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !dynamicTypeSize.isAccessibilitySize {
                    actionButton
                }
            }

            // Large text needs the full width, so the action drops below it.
            if dynamicTypeSize.isAccessibilitySize {
                actionButton
            }
        }
        .padding(14)
        .background(kind.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: AuraLayout.tileRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AuraLayout.tileRadius, style: .continuous)
                .strokeBorder(kind.tint.opacity(0.22), lineWidth: 1)
        }
    }

    @ViewBuilder private var actionButton: some View {
        if let actionTitle, let action {
            Button(action: action) {
                Text(actionTitle)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(kind.tint.auraTintedLabel(in: colorScheme))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(kind.tint.opacity(0.16), in: Capsule())
                    // A 44 pt target around the 36 pt capsule.
                    .frame(minHeight: AuraLayout.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AuraPressStyle(scale: 0.94))
            .padding(.vertical, -4)
        }
    }
}

/// A floating confirmation that slides in from the top.
struct AuraToast: View {
    let systemImage: String
    let text: String
    var tint: Color = .auraPositive

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.auraInk)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 48)
        .auraFloatingPanel(in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// What a list shows before it has anything to list.
struct AuraEmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var palette: AuraPalette = .sunrise
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                AuraBackdrop(palette: palette)
                    .clipShape(Circle())
                Image(systemName: systemImage)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 84, height: 84)
            .shadow(color: palette.blobs[1].opacity(0.35), radius: 18, y: 10)
            .padding(.bottom, 4)
            .accessibilityHidden(true)

            Text(title)
                .font(.auraTitle3)
                .foregroundStyle(Color.auraInk)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.auraInkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(AuraSecondaryButtonStyle())
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 36)
    }
}

// MARK: - Loading

private struct AuraShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var travelling = false

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(colorScheme == .dark ? 0.14 : 0.55), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.55)
                    .offset(x: travelling ? geo.size.width * 1.1 : -geo.size.width * 0.65)
                }
                .mask(content)
                .allowsHitTesting(false)
            }
            .onAppear {
                guard !reduceMotion else { return }
                // From rest each time: a tab switch brings the view back with
                // its old end state, which would leave the loop stopped.
                travelling = false
                DispatchQueue.main.async {
                    withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                        travelling = true
                    }
                }
            }
    }
}

extension View {
    /// Sweeps a soft highlight across placeholder content.
    func auraShimmer() -> some View {
        modifier(AuraShimmerModifier())
    }
}

/// A rounded placeholder block for skeleton loading states.
struct AuraSkeleton: View {
    /// The most it takes; it gives way when the row is narrower.
    var width: CGFloat? = nil
    var height: CGFloat = 14
    var radius: CGFloat = 7
    var color: Color = .auraFill

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(color)
            .frame(height: height)
            .frame(idealWidth: width, maxWidth: width ?? .infinity)
            .accessibilityHidden(true)
    }
}

/// A circular progress track with a rounded, gradient stroke.
struct AuraProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 12
    var colors: [Color] = [.auraWater, .auraSky]
    var track: Color = Color.auraInk.opacity(0.08)

    var body: some View {
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    AngularGradient(colors: colors + [colors.first ?? .auraWater], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.78), value: progress)
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}
