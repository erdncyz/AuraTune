import SwiftUI
import WidgetKit

struct DailyEntry: TimelineEntry {
    let date: Date
    let song: DailyWidgetState.Song
    let isEnglish: Bool
}

struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry { empty(isEnglish: prefersEnglish) }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        completion(entries(from: Date())[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        // The app plans the coming days together with their notifications and asks for
        // a new timeline whenever that plan changes.
        completion(Timeline(entries: entries(from: Date()), policy: .never))
    }

    /// The song of this moment, then each planned one when its notification arrives.
    private func entries(from now: Date) -> [DailyEntry] {
        guard let state = WidgetStore.daily, let current = state.song(at: now) else {
            return [empty(isEnglish: WidgetStore.water?.isEnglish ?? prefersEnglish)]
        }
        return [DailyEntry(date: now, song: current, isEnglish: state.isEnglish)]
            + state.songs.filter { $0.date > now }.map {
                DailyEntry(date: $0.date, song: $0, isEnglish: state.isEnglish)
            }
    }

    private var prefersEnglish: Bool { Locale.preferredLanguages.first?.hasPrefix("tr") != true }

    private func empty(isEnglish: Bool) -> DailyEntry {
        DailyEntry(date: Date(), song: .placeholder(isEnglish: isEnglish), isEnglish: isEnglish)
    }
}

struct DailyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.Kind.daily, provider: DailyProvider()) { entry in
            DailyWidgetView(entry: entry)
        }
        .configurationDisplayName("widget.daily.name")
        .description("widget.daily.description")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

private struct DailyWidgetView: View {
    let entry: DailyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL((family == .accessoryCircular ? WidgetLink.playDaily : WidgetLink.daily).url)
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    DailyWidgetSmallArt(song: entry.song)
                } else {
                    DailyWidgetGlow(song: entry.song)
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryRectangular:
            DailyLockRectangle(song: entry.song, isEnglish: entry.isEnglish)
        case .accessoryCircular:
            DailyLockCircle(song: entry.song, isEnglish: entry.isEnglish)
        case .accessoryInline:
            Label("\(entry.song.title) · \(entry.song.artist)", systemImage: "music.note")
        case .systemMedium:
            DailyWidgetMedium(song: entry.song, isEnglish: entry.isEnglish, listen: listenLink)
        case .systemLarge:
            DailyWidgetLarge(song: entry.song, isEnglish: entry.isEnglish, listen: listenLink)
        default:
            DailyWidgetSmall(song: entry.song, isEnglish: entry.isEnglish)
        }
    }

    private func listenLink(_ face: DailyListenFace) -> some View {
        Link(destination: WidgetLink.playDaily.url) { face }
    }
}
