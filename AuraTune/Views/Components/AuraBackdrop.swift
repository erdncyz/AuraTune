import SwiftUI
import UIKit

// MARK: - Palette

/// The colours of an "aura": a deep base tone with three soft, luminous blobs.
/// Every song, mood and time of day maps to one, which is what gives each
/// screen its own light while keeping a single visual language.
struct AuraPalette: Equatable, Hashable {
    var base: Color
    var blobs: [Color]

    init(base: Color, blobs: [Color]) {
        self.base = base
        // Always three blobs so the backdrop never has to branch.
        var filled = blobs
        while filled.count < 3 { filled.append(filled.last ?? base) }
        self.blobs = Array(filled.prefix(3))
    }

    init(base: UInt32, _ first: UInt32, _ second: UInt32, _ third: UInt32) {
        self.init(base: Color(rgb: base), blobs: [Color(rgb: first), Color(rgb: second), Color(rgb: third)])
    }
}

extension AuraPalette {
    // Every blob stays below a relative luminance of about 0.26, so white
    // text and glyphs keep their contrast anywhere on an aura.

    /// Brand palette taken from the app icon: apricot dawn into morning sky.
    static let sunrise = AuraPalette(base: 0x2A1320, 0xE0622B, 0xD9413A, 0x3B7FD9)
    static let dusk = AuraPalette(base: 0x1C1230, 0xD9437F, 0xE0682E, 0x6B4FE0)
    static let ocean = AuraPalette(base: 0x08202E, 0x1B8FA6, 0x2F6FE0, 0x27967F)
    static let forest = AuraPalette(base: 0x0D241B, 0x1F9463, 0x71902B, 0x1E7F96)
    static let ember = AuraPalette(base: 0x2A100E, 0xE0452B, 0xD96F26, 0xB02E5A)
    static let orchid = AuraPalette(base: 0x22102E, 0xB04FE0, 0xDB4F8E, 0x5A66E0)
    static let golden = AuraPalette(base: 0x2A1C0A, 0xC2761A, 0xE0622B, 0xA88524)
    static let midnight = AuraPalette(base: 0x0B1024, 0x4658E0, 0x7C55D9, 0x1F8FA8)
    static let rose = AuraPalette(base: 0x2B101E, 0xDB4468, 0xD9663A, 0xA94FC9)
    static let mint = AuraPalette(base: 0x0B2224, 0x1C967F, 0x3B7FD9, 0x579236)
    static let slate = AuraPalette(base: 0x141A24, 0x5E7399, 0x8068C9, 0x3B8FA6)
    static let copper = AuraPalette(base: 0x24130D, 0xC9683F, 0xAD7C2A, 0x96486A)
    static let daylight = AuraPalette(base: 0x0E2238, 0x3B7FD9, 0x1C967F, 0xC2761F)
    static let violet = AuraPalette(base: 0x191230, 0x6B4FE0, 0x8E6BE0, 0x3B7FD9)

    private static let seededChoices: [AuraPalette] = [
        .sunrise, .dusk, .ocean, .forest, .ember, .orchid,
        .golden, .midnight, .rose, .mint, .slate, .copper
    ]

    /// A stable palette for any string, so a song always wears the same colours.
    static func seeded(_ key: String) -> AuraPalette {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return seededChoices[Int(hash % UInt64(seededChoices.count))]
    }

    /// Follows the light outside: dawn, daylight, dusk and night.
    static func timeOfDay(_ date: Date = Date()) -> AuraPalette {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<11: return .sunrise
        case 11..<17: return .daylight
        case 17..<21: return .dusk
        default: return .midnight
        }
    }

    /// Builds a palette from colours sampled out of album artwork, tuned so
    /// white text stays readable on top of it.
    static func fromArtwork(_ colors: [UIColor]) -> AuraPalette? {
        guard !colors.isEmpty else { return nil }

        func components(_ color: UIColor) -> (h: CGFloat, s: CGFloat, b: CGFloat) {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return (h, s, b)
        }

        func luminance(h: CGFloat, s: CGFloat, b: CGFloat) -> CGFloat {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(hue: h, saturation: s, brightness: b, alpha: 1)
                .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func linear(_ channel: CGFloat) -> CGFloat {
                channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        let blobs: [Color] = colors.prefix(3).map { color in
            let c = components(color)
            // Greys stay grey; everything else gets a little more life.
            let saturation = c.s < 0.10 ? c.s : min(max(c.s * 1.15, 0.42), 0.90)
            var brightness = min(max(c.b, 0.50), 0.88)
            // Yellows and greens are far brighter to the eye than blues, so
            // the cap is on luminance rather than on brightness.
            while brightness > 0.30, luminance(h: c.h, s: saturation, b: brightness) > 0.25 {
                brightness -= 0.03
            }
            return Color(hue: c.h, saturation: saturation, brightness: brightness)
        }

        let anchor = components(colors[0])
        let base = Color(
            hue: anchor.h,
            saturation: anchor.s < 0.10 ? 0.06 : min(max(anchor.s, 0.35), 0.62),
            brightness: 0.14
        )
        return AuraPalette(base: base, blobs: blobs)
    }
}

// MARK: - Backdrop

/// Paints a palette as a soft, glowing field. Use it full-bleed behind hero
/// content (white text on top) or masked as a page wash.
struct AuraBackdrop: View {
    let palette: AuraPalette
    /// Lets the blobs drift slowly. Keep it for one hero per screen.
    var animated: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let side = max(size.width, size.height)

            ZStack {
                palette.base

                blob(palette.blobs[0], diameter: side * 1.25, x: -0.30, y: -0.32, dx: 0.12, dy: 0.07, in: size)
                blob(palette.blobs[1], diameter: side * 1.05, x: 0.36, y: -0.04, dx: -0.10, dy: 0.11, in: size)
                blob(palette.blobs[2], diameter: side * 1.20, x: -0.04, y: 0.46, dx: 0.08, dy: -0.10, in: size)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .onAppear {
            guard animated, !reduceMotion else { return }
            // Start from rest each time: a tab switch brings the view back with
            // the old end state, which would otherwise leave the loop stopped.
            drift = false
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) {
                    drift = true
                }
            }
        }
        // The blobs reach far beyond the frame. Clipping hides that part but
        // it would still catch the taps meant for whatever is next to it.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func blob(
        _ color: Color,
        diameter: CGFloat,
        x: CGFloat,
        y: CGFloat,
        dx: CGFloat,
        dy: CGFloat,
        in size: CGSize
    ) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: color.opacity(0.95), location: 0),
                        .init(color: color.opacity(0.50), location: 0.45),
                        .init(color: color.opacity(0), location: 1)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
            .offset(
                x: (x + (drift ? dx : 0)) * size.width,
                y: (y + (drift ? dy : 0)) * size.height
            )
    }
}

/// A faint aura at the top of a page that melts into the canvas. It gives each
/// tab its own light without competing with the content.
struct AuraPageWash: View {
    var palette: AuraPalette = .sunrise
    var height: CGFloat = 420
    /// Turned down while text scrolls across it, so small tinted labels keep
    /// their contrast.
    var isDimmed: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var strength: Double {
        colorScheme == .dark
            ? (isDimmed ? 0.20 : 0.30)
            : (isDimmed ? 0.15 : 0.42)
    }

    var body: some View {
        // The glow is only an overlay: its fixed height must never make a page
        // taller than the space it has, as it would with the keyboard up.
        Color.clear
            .overlay(alignment: .top) {
                AuraBackdrop(palette: AuraPalette(base: .clear, blobs: palette.blobs))
                    .opacity(strength)
                    .frame(height: height)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black.opacity(0.55), location: 0.5),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .ignoresSafeArea(edges: [.top, .horizontal])
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Darkens the lower part of an aura so white text keeps its contrast.
struct AuraLegibilityScrim: View {
    var body: some View {
        LinearGradient(
            colors: [Color.black.opacity(0.14), Color.black.opacity(0.46)],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
