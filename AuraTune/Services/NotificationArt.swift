import SwiftUI
import UIKit
@preconcurrency import UserNotifications

/// The pictures notifications carry: a thumbnail in the banner, large when opened.
enum NotificationArt {
    enum DayPart: String {
        case morning, afternoon, evening

        init(hour: Int) {
            switch hour {
            case ..<12: self = .morning
            case 12..<18: self = .afternoon
            default: self = .evening
            }
        }
    }

    static func water(_ part: DayPart) -> UNNotificationAttachment? {
        waterFile(part).flatMap { attachment(copying: $0) }
    }

    /// iOS moves an attached file away, so every notification gets a copy of its own.
    static func attachment(copying file: URL) -> UNNotificationAttachment? {
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(file.pathExtension)
        do {
            try FileManager.default.copyItem(at: file, to: copy)
            return try UNNotificationAttachment(identifier: copy.lastPathComponent, url: copy)
        } catch {
            try? FileManager.default.removeItem(at: copy)
            return nil
        }
    }

    /// Drawn once per part of the day, then kept.
    private static func waterFile(_ part: DayPart) -> URL? {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let file = folder.appendingPathComponent("water-notification-v2-\(part.rawValue).jpg")
        if FileManager.default.fileExists(atPath: file.path) { return file }

        let renderer = ImageRenderer(content: WaterNotificationArt(part: part).frame(width: 450, height: 300))
        renderer.scale = 2
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.82),
              (try? data.write(to: file, options: .atomic)) != nil else { return nil }
        return file
    }
}

/// A drop over calm water in the light of the hour. Everything that matters sits in
/// the middle, because the banner shows only a square of it.
struct WaterNotificationArt: View {
    let part: NotificationArt.DayPart

    private var sky: [Color] {
        switch part {
        case .morning: return [Color(rgb: 0xFFB27A), Color(rgb: 0xF7D9B8), Color(rgb: 0x8FD3E0)]
        case .afternoon: return [Color(rgb: 0x3C9BE0), Color(rgb: 0x8AD4EE), Color(rgb: 0xCDF1F2)]
        case .evening: return [Color(rgb: 0x1B1B4B), Color(rgb: 0x4A3F8F), Color(rgb: 0x2F7FA8)]
        }
    }

    private var light: Color {
        part == .evening ? Color(rgb: 0xE9E4FF) : Color(rgb: 0xFFF6DC)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            RadialGradient(
                colors: [light.opacity(0.85), light.opacity(0.28), light.opacity(0)],
                center: .center,
                startRadius: 0,
                endRadius: 250
            )
            WaveShape(level: 0.34, phase: 0.45, amplitude: 0.035)
                .fill(Color(rgb: 0x35B1C9, alpha: 0.55))
            WaveShape(level: 0.27, phase: 0.05, amplitude: 0.03)
                .fill(LinearGradient(
                    colors: [Color(rgb: 0x1F97B8), Color(rgb: 0x0D4B87)],
                    startPoint: .center,
                    endPoint: .bottom
                ))

            drop
                .frame(width: 124, height: 168)
                .offset(y: -8)
        }
    }

    private var drop: some View {
        ZStack {
            DropShape()
                .fill(LinearGradient(
                    colors: [Color(rgb: 0x7FE3F2), Color(rgb: 0x1C8FC4), Color(rgb: 0x0C4C93)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .shadow(color: Color(rgb: 0x0A3A66, alpha: 0.45), radius: 16, y: 12)
            DropShape()
                .stroke(.white.opacity(0.55), lineWidth: 2)
            Ellipse()
                .fill(.white.opacity(0.75))
                .frame(width: 17, height: 40)
                .rotationEffect(.degrees(24))
                .offset(x: -30, y: 26)
        }
    }
}

nonisolated private struct DropShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2
        let centre = CGPoint(x: rect.midX, y: rect.maxY - radius)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: centre.y),
            control1: CGPoint(x: rect.midX + radius * 0.25, y: rect.minY + rect.height * 0.22),
            control2: CGPoint(x: rect.maxX, y: centre.y - radius * 0.75)
        )
        path.addArc(center: centre, radius: radius, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.minX, y: centre.y - radius * 0.75),
            control2: CGPoint(x: rect.midX - radius * 0.25, y: rect.minY + rect.height * 0.22)
        )
        path.closeSubpath()
        return path
    }
}
