import SwiftUI

// MARK: - Shape

/// The outline of each container in a box from (0, 0) to (1, 1).
private nonisolated struct ContainerProfile {
    struct Part {
        var rect: CGRect
        /// Corner radius as a share of the part's height.
        var radius: CGFloat = 0.3
    }

    /// Width divided by height.
    var aspect: CGFloat
    /// Half the width of the opening.
    var neck: CGFloat
    var neckTop: CGFloat
    var neckEnd: CGFloat
    var shoulderEnd: CGFloat
    /// How far the sides move in halfway down, as a grip.
    var waist: CGFloat = 0
    /// How much narrower each side is at the bottom.
    var taper: CGFloat = 0
    /// Corner radius at the bottom, as a share of the width.
    var corner: CGFloat = 0.18
    /// The part of the width the body takes; a handle needs the rest.
    var bodyWidth: CGFloat = 1
    /// Where the water stands when it is full.
    var fullLine: CGFloat
    var cap: [Part] = []
    var capColor: UInt32 = 0xFFFFFF

    init(_ style: WaterContainer.Style) {
        switch style {
        case .glass:
            aspect = 0.74; neck = 0.5; neckTop = 0; neckEnd = 0; shoulderEnd = 0
            taper = 0.12; corner = 0.14; fullLine = 0.10
        case .bottle:
            aspect = 0.40; neck = 0.20; neckTop = 0.09; neckEnd = 0.13; shoulderEnd = 0.33
            waist = 0.07; corner = 0.16; fullLine = 0.20
            cap = [Part(rect: CGRect(x: 0.25, y: 0, width: 0.50, height: 0.085))]
            capColor = 0x5CC8FF
        case .sport:
            aspect = 0.42; neck = 0.36; neckTop = 0.21; neckEnd = 0.22; shoulderEnd = 0.32
            waist = 0.10; corner = 0.20; fullLine = 0.27
            cap = [
                Part(rect: CGRect(x: 0.38, y: 0, width: 0.24, height: 0.11), radius: 0.35),
                Part(rect: CGRect(x: 0.08, y: 0.09, width: 0.84, height: 0.115), radius: 0.35)
            ]
            capColor = 0xFF8A5C
        case .flask:
            aspect = 0.36; neck = 0.40; neckTop = 0.18; neckEnd = 0.19; shoulderEnd = 0.26
            corner = 0.20; fullLine = 0.23
            cap = [
                Part(rect: CGRect(x: 0.30, y: 0, width: 0.40, height: 0.06), radius: 0.5),
                Part(rect: CGRect(x: 0.06, y: 0.045, width: 0.88, height: 0.13), radius: 0.28)
            ]
            capColor = 0xB9A5FF
        case .carafe:
            aspect = 0.36; neck = 0.17; neckTop = 0.07; neckEnd = 0.24; shoulderEnd = 0.47
            corner = 0.14; fullLine = 0.27
            cap = [Part(rect: CGRect(x: 0.35, y: 0, width: 0.30, height: 0.09), radius: 0.25)]
            capColor = 0xE2B27C
        case .jug:
            aspect = 0.62; neck = 0.24; neckTop = 0.12; neckEnd = 0.15; shoulderEnd = 0.32
            corner = 0.16; bodyWidth = 0.80; fullLine = 0.23
            cap = [Part(rect: CGRect(x: 0.18, y: 0, width: 0.44, height: 0.11))]
            capColor = 0x74E0B4
        }
    }
}

nonisolated struct WaterContainerShape: Shape {
    let style: WaterContainer.Style

    func path(in rect: CGRect) -> Path {
        let profile = ContainerProfile(style)
        let width = rect.width * profile.bodyWidth
        /// `side` is -1 on the left and 1 on the right, `half` the distance from the middle.
        func point(_ side: CGFloat, _ half: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + width * (0.5 + side * half), y: rect.minY + rect.height * y)
        }
        let bottom = 0.5 - profile.taper
        let corner = profile.corner * width / rect.height
        let middle = (profile.shoulderEnd + 1 - corner) / 2
        let grip = 0.5 - profile.waist - profile.taper / 2

        var path = Path()
        path.move(to: point(-1, profile.neck, profile.neckTop))
        path.addLine(to: point(1, profile.neck, profile.neckTop))
        path.addLine(to: point(1, profile.neck, profile.neckEnd))
        let shoulder = (profile.neckEnd + profile.shoulderEnd) / 2
        path.addCurve(
            to: point(1, 0.5, profile.shoulderEnd),
            control1: point(1, profile.neck, shoulder), control2: point(1, 0.5, shoulder)
        )
        let upper = (profile.shoulderEnd + middle) / 2
        let lower = (middle + 1 - corner) / 2
        if profile.waist > 0 {
            path.addCurve(to: point(1, grip, middle), control1: point(1, 0.5, upper), control2: point(1, grip, upper))
            path.addCurve(to: point(1, bottom, 1 - corner), control1: point(1, grip, lower), control2: point(1, bottom, lower))
        } else {
            path.addLine(to: point(1, bottom, 1 - corner))
        }
        path.addQuadCurve(to: point(1, bottom - profile.corner, 1), control: point(1, bottom, 1))
        path.addLine(to: point(-1, bottom - profile.corner, 1))
        path.addQuadCurve(to: point(-1, bottom, 1 - corner), control: point(-1, bottom, 1))
        if profile.waist > 0 {
            path.addCurve(to: point(-1, grip, middle), control1: point(-1, bottom, lower), control2: point(-1, grip, lower))
            path.addCurve(to: point(-1, 0.5, profile.shoulderEnd), control1: point(-1, grip, upper), control2: point(-1, 0.5, upper))
        } else {
            path.addLine(to: point(-1, 0.5, profile.shoulderEnd))
        }
        path.addCurve(
            to: point(-1, profile.neck, profile.neckEnd),
            control1: point(-1, 0.5, shoulder), control2: point(-1, profile.neck, shoulder)
        )
        path.closeSubpath()
        return path
    }
}

private nonisolated struct ContainerCapShape: Shape {
    let style: WaterContainer.Style

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for part in ContainerProfile(style).cap {
            let frame = CGRect(
                x: rect.minX + part.rect.minX * rect.width,
                y: rect.minY + part.rect.minY * rect.height,
                width: part.rect.width * rect.width,
                height: part.rect.height * rect.height
            )
            path.addRoundedRect(
                in: frame,
                cornerSize: CGSize(width: frame.height * part.radius, height: frame.height * part.radius),
                style: .continuous
            )
        }
        return path
    }
}

private nonisolated struct ContainerHandleShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: point(0.80, 0.36))
        path.addCurve(to: point(0.80, 0.74), control1: point(1.02, 0.34), control2: point(1.02, 0.76))
        return path
    }
}

// MARK: - Art

/// A container on a dark or vivid ground, holding `level` of its water from 0 to 1.
struct WaterContainerArt: View {
    enum Finish {
        /// Glass, coloured cap and blue water.
        case full
        /// White only, for the Lock Screen and small rows.
        case plain
    }

    let style: WaterContainer.Style
    var level: Double
    var finish = Finish.full
    /// Moves the surface; animate it for a gentle swell.
    var phase: Double = 0.1

    var body: some View {
        let profile = ContainerProfile(style)

        GeometryReader { geo in
            let line = max(1, min(geo.size.height * 0.014, 3))
            let shape = WaterContainerShape(style: style)

            ZStack {
                if profile.bodyWidth < 1 {
                    ContainerHandleShape()
                        .stroke(.white.opacity(finish == .full ? 0.55 : 0.7), style: StrokeStyle(lineWidth: line * 3, lineCap: .round))
                }

                shape.fill(.white.opacity(finish == .full ? 0.14 : 0.22))

                water(height: 1 - profile.fullLine)
                    .clipShape(shape)

                if finish == .full {
                    // Light that falls on the left side of the body.
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0), location: 0.06),
                            .init(color: .white.opacity(0.38), location: 0.15),
                            .init(color: .white.opacity(0.06), location: 0.28),
                            .init(color: .white.opacity(0), location: 0.70),
                            .init(color: .white.opacity(0.16), location: 0.96)
                        ],
                        startPoint: .leading,
                        endPoint: UnitPoint(x: profile.bodyWidth, y: 0.5)
                    )
                    .clipShape(shape)
                }

                shape.stroke(.white.opacity(finish == .full ? 0.75 : 0.6), lineWidth: line)

                ContainerCapShape(style: style)
                    .fill(finish == .full ? Color(rgb: profile.capColor) : .white)
            }
        }
        .aspectRatio(profile.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func water(height: Double) -> some View {
        let level = min(max(level, 0), 1)
        // Always there, also when empty, so that the surface can rise from the bottom.
        if finish == .full {
            WaveShape(level: level * height + (level > 0 ? 0.02 : -0.05), phase: phase + 0.45, amplitude: 0.012)
                .fill(Color(rgb: 0x9BE7F2, alpha: 0.65))
            WaveShape(level: level > 0 ? level * height : -0.05, phase: phase, amplitude: 0.012)
                .fill(LinearGradient(
                    colors: [Color(rgb: 0x5FD3EE), Color(rgb: 0x1C74D0)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
        } else {
            WaveShape(level: level > 0 ? level * height : -0.05, phase: phase, amplitude: 0.01)
                .fill(.white)
        }
    }
}

/// Every container the day's goal takes, filled as far as they have been drunk.
struct WaterContainerRow: View {
    let container: WaterContainer
    let millilitres: Int
    let goal: Int
    var spacing: CGFloat = 6

    var body: some View {
        let count = max(1, container.count(for: goal))
        let columns = count <= 5 ? count : count <= 8 ? 4 : count <= 12 ? 6 : 8
        let rows = (count + columns - 1) / columns

        VStack(spacing: spacing) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(row * columns..<min((row + 1) * columns, count), id: \.self) { index in
                        WaterContainerArt(
                            style: container.style,
                            level: Double(millilitres) / Double(container.millilitres) - Double(index)
                        )
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
