import SwiftUI
import UIKit
import WidgetKit

// The Lock Screen draws in one colour, so these views rely on shape and opacity only.

// MARK: - Water

/// The day's progress as a ring around the number of glasses.
struct WaterLockCircle: View {
    let values: WaterWidgetValues

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.25), lineWidth: 5)
            Circle()
                .trim(from: 0, to: values.progress)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: 0) {
                Image(systemName: values.isDone ? "checkmark" : "drop.fill")
                    .font(.system(size: 12, weight: .bold))
                    .widgetAccentable()
                Text("\(values.glasses)")
                    .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(4)
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.title)
        .accessibilityValue(values.countText)
    }
}

/// `add` wraps the button's face: a real button on the widget, nothing in a preview.
struct WaterLockRectangle<Add: View>: View {
    let values: WaterWidgetValues
    @ViewBuilder let add: (WaterLockAddFace) -> Add

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: values.isDone ? "checkmark.seal.fill" : "drop.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(values.countText)
                }
                .font(.system(size: 15, weight: .bold))
                .widgetAccentable()
                bar
                Text(values.nextText ?? values.statusText)
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)

            add(WaterLockAddFace(values: values))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var bar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                if values.glasses > 0 {
                    Capsule()
                        .fill(.white)
                        .frame(width: max(geo.size.height, geo.size.width * values.progress))
                        .widgetAccentable()
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct WaterLockAddFace: View {
    let values: WaterWidgetValues

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(.white.opacity(0.25), in: Circle())
            .contentShape(Circle())
            .opacity(values.canAdd ? 1 : 0.5)
            .accessibilityLabel(values.addTitle)
    }
}

// MARK: - Today's pick

/// The cover with a play mark; a tap plays the song.
struct DailyLockCircle: View {
    let song: DailyWidgetState.Song
    let isEnglish: Bool

    var body: some View {
        ZStack {
            DailyLockCover(song: song)
                .overlay(.black.opacity(0.35))
                .clipShape(Circle())
            Circle()
                .strokeBorder(.white.opacity(0.6), lineWidth: 2)
            Image(systemName: "play.fill")
                .font(.system(size: 21, weight: .bold))
                .offset(x: 1.5)
                .widgetAccentable()
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEnglish ? "Listen to \(song.title), \(song.artist)" : "Dinle: \(song.title), \(song.artist)")
    }
}

struct DailyLockRectangle: View {
    let song: DailyWidgetState.Song
    let isEnglish: Bool

    var body: some View {
        HStack(spacing: 10) {
            DailyLockCover(song: song)
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(isEnglish ? "Today's song" : "Günün şarkısı")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(0.8)
                Text(song.title)
                    .font(.system(size: 16, weight: .bold))
                    .widgetAccentable()
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct DailyLockCover: View {
    let song: DailyWidgetState.Song

    var body: some View {
        if let image = song.coverImage?.preparingThumbnail(of: CGSize(width: 180, height: 180)) {
            Color.clear
                .overlay { Image(uiImage: image).resizable().aspectRatio(contentMode: .fill) }
                .clipped()
        } else {
            Color.white.opacity(0.2)
                .overlay {
                    Image(systemName: "music.note").font(.system(size: 20, weight: .semibold))
                }
        }
    }
}
