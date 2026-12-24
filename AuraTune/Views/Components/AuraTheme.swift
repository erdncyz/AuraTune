import SwiftUI
import UIKit

// MARK: - Colors

extension Color {
    /// Builds a colour that follows the light/dark appearance from two 0xRRGGBB values.
    /// Nonisolated because UIKit may resolve the dynamic provider off the main thread.
    nonisolated init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let value = isDark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: CGFloat(isDark ? darkAlpha : lightAlpha)
            )
        })
    }

    // Surfaces
    /// Page background.
    static let auraCanvas = Color(light: 0xF6F3EE, dark: 0x0C0D11)
    /// Cards and sheets that sit on the canvas.
    static let auraCard = Color(light: 0xFFFFFF, dark: 0x17181E)
    /// Recessed areas: inputs, unselected chips, nested tiles.
    static let auraFill = Color(light: 0xEFEBE4, dark: 0x23242C)
    /// Knobs and thumbs that sit on top of a fill.
    static let auraRaised = Color(light: 0xFFFFFF, dark: 0x3A3B46)
    /// Separators and 1 pt outlines.
    static let auraHairline = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)

    // Text
    static let auraInk = Color(light: 0x18171C, dark: 0xF4F2EE)
    static let auraInkSoft = Color(light: 0x5E5C66, dark: 0xA8A6B0)
    /// The quietest text that still passes contrast, also inside inputs and tiles.
    static let auraInkFaint = Color(light: 0x6A6872, dark: 0x8F8D99)

    // Brand
    /// Sunrise coral for fills, icons and key highlights.
    static let auraAccent = Color(light: 0xE5532D, dark: 0xF0683F)
    /// Coral tuned for small text on the canvas, a card or `auraAccentSoft`.
    static let auraAccentText = Color(light: 0xAB3717, dark: 0xFF9A76)
    static let auraAccentSoft = Color(light: 0xE5532D, dark: 0xF0683F, lightAlpha: 0.12, darkAlpha: 0.20)
    /// Morning-sky blue, the second brand colour.
    static let auraSky = Color(light: 0x2A78C8, dark: 0x74B9FF)
    /// Warm amber for highlights.
    static let auraSun = Color(light: 0xB87508, dark: 0xFFC466)

    // Feature tints
    static let auraWater = Color(light: 0x0B7C8E, dark: 0x4DD6E6)
    static let auraMedicine = Color(light: 0x7F56D9, dark: 0xB39DFF)

    // Status (same names as before, now adaptive)
    static let auraPositive = Color(light: 0x1B7F53, dark: 0x4CD08D)
    static let auraCaution = Color(light: 0xB5760F, dark: 0xF2B84B)
    static let auraNegative = Color(light: 0xC93A32, dark: 0xFF7B72)
}

extension ShapeStyle where Self == LinearGradient {
    /// The brand's sunrise gradient, used for primary actions. Deep enough for
    /// a white label anywhere on it.
    static var auraSunrise: LinearGradient {
        LinearGradient(
            colors: [Color(rgb: 0xCF4A27), Color(rgb: 0xB9361F)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// The same sunrise at full brightness, for buttons that only carry a glyph.
    static var auraSunriseBright: LinearGradient {
        LinearGradient(
            colors: [Color(rgb: 0xF4703F), Color(rgb: 0xDC412D)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Contrast

/// Relative luminance and contrast as WCAG defines them.
private struct AuraLuma {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat

    init(_ color: Color, in scheme: ColorScheme) {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: red, green: green, blue: blue)
    }

    init(red: CGFloat, green: CGFloat, blue: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var luminance: CGFloat {
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: AuraLuma) -> CGFloat {
        let mine = luminance, theirs = other.luminance
        return (max(mine, theirs) + 0.05) / (min(mine, theirs) + 0.05)
    }

    func darkened(by factor: CGFloat) -> AuraLuma {
        AuraLuma(red: red * factor, green: green * factor, blue: blue * factor)
    }

    func blended(over ground: AuraLuma, opacity: CGFloat) -> AuraLuma {
        AuraLuma(
            red: red * opacity + ground.red * (1 - opacity),
            green: green * opacity + ground.green * (1 - opacity),
            blue: blue * opacity + ground.blue * (1 - opacity)
        )
    }

    var color: Color {
        Color(.sRGB, red: Double(red), green: Double(green), blue: Double(blue), opacity: 1)
    }
}

extension Color {
    /// White or near-black, whichever reads better on top of this colour.
    func auraReadableLabel(in scheme: ColorScheme) -> Color {
        let fill = AuraLuma(self, in: scheme)
        let ink = Color(rgb: 0x15141A)
        let onWhite = fill.contrast(with: AuraLuma(.white, in: scheme))
        let onInk = fill.contrast(with: AuraLuma(ink, in: scheme))
        return onWhite >= onInk ? .white : ink
    }

    /// This colour as small text on a pale fill of itself: badges, tinted
    /// buttons, banner actions. Light mode darkens it until it reads there;
    /// the dark mode tints are bright enough as they are.
    func auraTintedLabel(in scheme: ColorScheme) -> Color {
        guard scheme == .light else { return self }

        let tint = AuraLuma(self, in: scheme)
        let ground = tint.blended(over: AuraLuma(.auraCanvas, in: scheme), opacity: 0.16)
        guard tint.contrast(with: ground) < 4.5 else { return self }

        var factor: CGFloat = 1
        var label = tint
        while factor > 0.4, label.contrast(with: ground) < 4.6 {
            factor -= 0.04
            label = tint.darkened(by: factor)
        }
        return label.color
    }
}

// MARK: - Typography

extension Font {
    /// Screen titles.
    static let auraLargeTitle = Font.system(.largeTitle, design: .serif, weight: .bold)
    /// Hero song titles and sheet titles.
    static let auraTitle1 = Font.system(.title, design: .serif, weight: .bold)
    /// Section titles.
    static let auraTitle2 = Font.system(.title2, design: .serif, weight: .bold)
    /// Card titles.
    static let auraTitle3 = Font.system(.title3, design: .serif, weight: .semibold)

    /// Large figures such as litres and counters.
    static func auraNumeral(_ style: Font.TextStyle = .title) -> Font {
        .system(style, design: .rounded, weight: .bold).monospacedDigit()
    }
}

extension View {
    /// Small tracked capitals above a title.
    func auraEyebrow(_ color: Color = .auraInkSoft) -> some View {
        font(.caption.weight(.bold))
            .tracking(1.3)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}

// MARK: - Layout

enum AuraLayout {
    static let pagePadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 32
    static let cardPadding: CGFloat = 20
    static let cardRadius: CGFloat = 26
    static let tileRadius: CGFloat = 18
    static let chipRadius: CGFloat = 14
    static let controlHeight: CGFloat = 54
    static let minTap: CGFloat = 44
    static let contentMaxWidth: CGFloat = 640
    /// Room for "05" before a song in a numbered list; scale it with `.footnote`.
    static let songIndexWidth: CGFloat = 21
}

extension View {
    /// Centers content in a readable column on wide screens.
    func auraColumn(maxWidth: CGFloat = AuraLayout.contentMaxWidth) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Appearance preference

enum AuraAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "appAppearance"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .system: return isEnglish ? "System" : "Sistem"
        case .light: return isEnglish ? "Light" : "Açık"
        case .dark: return isEnglish ? "Dark" : "Koyu"
        }
    }
}

// MARK: - Haptics

enum AuraHaptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
