import Combine
import SwiftUI
import UIKit
import WidgetKit

/// Hands the widgets what they show, and redraws them when it has changed.
enum WidgetPublisher {
    /// Sent when the planned songs have changed, for previews that are on screen.
    static let dailyDidChange = PassthroughSubject<Void, Never>()

    static func publish(_ settings: WaterSettings, reminderMinutes: [Int], absorbed: WidgetWaterLog) {
        let state = waterState(
            settings,
            isEnglish: LanguageManager.shared.currentLanguage == "en",
            reminderMinutes: reminderMinutes,
            absorbed: absorbed
        )
        if WidgetStore.save(state) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.Kind.water)
        }
    }

    static func waterState(
        _ settings: WaterSettings,
        isEnglish: Bool,
        reminderMinutes: [Int],
        absorbed: WidgetWaterLog = WidgetWaterLog()
    ) -> WaterWidgetState {
        WaterWidgetState(
            isEnglish: isEnglish,
            container: settings.container,
            goalMillilitres: settings.dailyGoalMillilitres,
            maximumMillilitres: settings.maximumMillilitres,
            millilitres: settings.millilitresToday,
            day: settings.lastLogDate,
            absorbed: absorbed,
            reminderMinutes: reminderMinutes
        )
    }

    /// The same songs, on the same days, as the notifications.
    static func publish(_ plan: [(date: Date, song: SongSuggestion)], platform: String) {
        let known = WidgetStore.daily?.songs ?? []
        let state = DailyWidgetState(
            isEnglish: LanguageManager.shared.currentLanguage == "en",
            platform: platform,
            songs: plan.map { date, song in
                let palette = ArtworkService.shared.cachedPalette(for: song)
                // After a new start the colours of a cover are not in memory, but the
                // widget still has them.
                let earlier = palette == nil
                    ? known.first { $0.cover != nil && $0.title == song.title && $0.artist == song.artist }
                    : nil
                let colours = palette ?? .seeded(song.stableKey)
                return .init(
                    date: date,
                    title: song.title,
                    artist: song.artist,
                    message: song.message,
                    cover: coverURL(for: song)?.lastPathComponent,
                    base: earlier?.base ?? hex(colours.base),
                    blobs: earlier?.blobs ?? colours.blobs.map { hex($0) }
                )
            }
        )
        guard WidgetStore.save(state) else { return }
        removeCovers(except: Set(state.songs.compactMap(\.cover)))
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.Kind.daily)
        dailyDidChange.send()
    }

    static func clearDaily() {
        guard WidgetStore.save(DailyWidgetState?.none) else { return }
        removeCovers(except: [])
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.Kind.daily)
        dailyDidChange.send()
    }

    // MARK: - Covers

    /// The stored cover, if there is one; shared by the widget and the notification.
    static func coverURL(for song: SongSuggestion) -> URL? {
        let url = coverLocation(for: song)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Stores the covers that are still missing.
    /// - Returns: whether a new one has arrived.
    static func loadCovers(for songs: [SongSuggestion]) async -> Bool {
        var hasNew = false
        for song in songs where coverURL(for: song) == nil {
            guard !Task.isCancelled else { break }
            guard let image = await ArtworkService.shared.image(for: song, quality: .large, isOnScreen: false) else {
                continue
            }
            _ = await ArtworkService.shared.palette(for: song, isOnScreen: false)

            // Large enough for the large widget, small enough for its memory limit.
            let size = CGSize(width: 600, height: 600)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.84) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            if (try? data.write(to: coverLocation(for: song), options: .atomic)) != nil { hasNew = true }
        }
        return hasNew
    }

    private static func coverLocation(for song: SongSuggestion) -> URL {
        // `hashValue` differs from launch to launch, so the name is hashed by hand.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in song.stableKey.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return WidgetStore.coverFolder.appendingPathComponent(String(hash, radix: 16) + ".jpg")
    }

    private static func removeCovers(except names: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: WidgetStore.coverFolder,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files where !names.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static func hex(_ color: Color) -> UInt32 {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}

/// Keeps a tapped widget's destination until the signed-in screens are there to show it.
final class WidgetNavigator: ObservableObject {
    static let shared = WidgetNavigator()
    @Published var pending: WidgetLink?

    func open(_ url: URL) {
        if let link = WidgetLink(rawValue: url.absoluteString) { pending = link }
    }
}
