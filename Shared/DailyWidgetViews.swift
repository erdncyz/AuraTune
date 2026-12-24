import SwiftUI
import UIKit
import WidgetKit

// MARK: - Art

/// The soft light of a song: its cover's colours, as on the app's own cards.
struct DailyWidgetGlow: View {
    let song: DailyWidgetState.Song

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            ZStack {
                Color(rgb: song.base)
                glow(0, side * 1.25, x: -0.30, y: -0.32, in: geo.size)
                glow(1, side * 1.05, x: 0.36, y: -0.04, in: geo.size)
                glow(2, side * 1.20, x: -0.04, y: 0.46, in: geo.size)
                Color.black.opacity(0.16)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private func glow(_ index: Int, _ diameter: CGFloat, x: CGFloat, y: CGFloat, in size: CGSize) -> some View {
        let color = Color(rgb: index < song.blobs.count ? song.blobs[index] : song.base)
        return Circle()
            .fill(RadialGradient(
                colors: [color.opacity(0.95), color.opacity(0.5), color.opacity(0)],
                center: .center,
                startRadius: 0,
                endRadius: diameter / 2
            ))
            .frame(width: diameter, height: diameter)
            .offset(x: x * size.width, y: y * size.height)
    }
}

struct DailyWidgetCover: View {
    let song: DailyWidgetState.Song

    var body: some View {
        if let image = song.coverImage {
            fullColour(Image(uiImage: image).resizable())
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                DailyWidgetGlow(song: song)
                Image(systemName: "music.note")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    /// Keeps the cover recognisable when the Home Screen is tinted.
    @ViewBuilder private func fullColour(_ image: Image) -> some View {
        if #available(iOS 18.0, *) {
            image.widgetAccentedRenderingMode(.fullColor)
        } else {
            image
        }
    }
}

nonisolated extension DailyWidgetState.Song {
    var coverImage: UIImage? {
        cover.flatMap { UIImage(contentsOfFile: WidgetStore.coverFolder.appendingPathComponent($0).path) }
    }

    /// Stands in until the first song has been found.
    static func placeholder(isEnglish: Bool) -> Self {
        .init(
            date: .distantPast,
            title: isEnglish ? "Your song is on its way" : "Şarkın yolda",
            artist: "AuraTune",
            message: isEnglish
                ? "Open AuraTune once and today's pick will appear here."
                : "AuraTune'u bir kez aç, günün önerisi burada görünsün.",
            cover: nil,
            base: 0x2A1320,
            blobs: [0xE0622B, 0xD9413A, 0x3B7FD9]
        )
    }
}

/// The cover fills the small widget; a shade under the words keeps them readable.
struct DailyWidgetSmallArt: View {
    let song: DailyWidgetState.Song

    var body: some View {
        // The cover is laid over a clear base, so its own size never leaks out.
        Color.clear
            .overlay { DailyWidgetCover(song: song) }
            .clipped()
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.42), location: 0),
                        .init(color: .black.opacity(0.10), location: 0.34),
                        .init(color: .black.opacity(0.82), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Content

struct DailyWidgetSmall: View {
    let song: DailyWidgetState.Song
    let isEnglish: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Covers often carry words of their own right here.
            DailyWidgetEyebrow(isEnglish: isEnglish)
                .labelStyle(.titleOnly)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(.leading, -3)
            Spacer(minLength: 0)
            Text(song.title)
                .font(.system(size: 18, weight: .bold, design: .serif))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(song.artist)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// `listen` wraps the button's face: a link on the widget, nothing in a preview.
struct DailyWidgetMedium<Listen: View>: View {
    let song: DailyWidgetState.Song
    let isEnglish: Bool
    @ViewBuilder let listen: (DailyListenFace) -> Listen

    var body: some View {
        HStack(spacing: 16) {
            DailyWidgetFramedCover(song: song)
                .aspectRatio(1, contentMode: .fit)

            VStack(alignment: .leading, spacing: 3) {
                DailyWidgetEyebrow(isEnglish: isEnglish)
                Spacer(minLength: 0)
                Text(song.title)
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                Spacer(minLength: 0)
                listen(DailyListenFace(isEnglish: isEnglish))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DailyWidgetLarge<Listen: View>: View {
    let song: DailyWidgetState.Song
    let isEnglish: Bool
    @ViewBuilder let listen: (DailyListenFace) -> Listen

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DailyWidgetEyebrow(isEnglish: isEnglish)
            DailyWidgetFramedCover(song: song)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 23, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(song.artist)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                listen(DailyListenFace(isEnglish: isEnglish))
            }

            Text(song.message)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct DailyWidgetFramedCover: View {
    let song: DailyWidgetState.Song

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Color.clear
            .overlay { DailyWidgetCover(song: song) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            .shadow(color: .black.opacity(0.30), radius: 9, y: 5)
            .accessibilityHidden(true)
    }
}

private struct DailyWidgetEyebrow: View {
    let isEnglish: Bool

    var body: some View {
        Label(isEnglish ? "Today's pick" : "Günün önerisi", systemImage: "sun.max.fill")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Color(rgb: 0xFFE0B0))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

struct DailyListenFace: View {
    let isEnglish: Bool

    var body: some View {
        Label(isEnglish ? "Listen" : "Dinle", systemImage: "play.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(rgb: 0x18171C))
            .fixedSize()
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(.white, in: Capsule())
    }
}
