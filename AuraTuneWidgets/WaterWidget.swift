import AppIntents
import SwiftUI
import WidgetKit

/// The plus on the widget. It runs without opening the app, which takes the water
/// over the next time it is active.
struct LogGlassIntent: AppIntent {
    static let title: LocalizedStringResource = "widget.water.add"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        WidgetStore.logContainerFromWidget()
        return .result()
    }
}

struct WaterEntry: TimelineEntry {
    let date: Date
    let state: WaterWidgetState
    let log: WidgetWaterLog
}

struct WaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterEntry { sample }

    func getSnapshot(in context: Context, completion: @escaping (WaterEntry) -> Void) {
        completion(context.isPreview && WidgetStore.water == nil ? sample : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterEntry>) -> Void) {
        let now = Date()
        let current = entry(at: now)
        // Redrawn when a reminder has passed, and at midnight, when the glass is empty again.
        var dates = [now]
        while let next = current.state.nextReminder(after: dates[dates.count - 1]) { dates.append(next) }
        let today = Calendar.current.startOfDay(for: now)
        dates.append(Calendar.current.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400))

        completion(Timeline(
            entries: dates.map { WaterEntry(date: $0, state: current.state, log: current.log) },
            policy: .atEnd
        ))
    }

    private func entry(at date: Date) -> WaterEntry {
        WaterEntry(date: date, state: WidgetStore.water ?? WaterWidgetState(), log: WidgetStore.waterLog)
    }

    private var sample: WaterEntry {
        let isEnglish = Locale.preferredLanguages.first?.hasPrefix("tr") != true
        let state = WaterWidgetState(
            isEnglish: isEnglish,
            container: WaterContainer(style: .sport, millilitres: 750),
            goalMillilitres: 2250,
            millilitres: 1500,
            day: Date()
        )
        return WaterEntry(date: Date(), state: state, log: WidgetWaterLog())
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.Kind.water, provider: WaterProvider()) { entry in
            WaterWidgetView(values: WaterWidgetValues(state: entry.state, log: entry.log, date: entry.date))
        }
        .configurationDisplayName("widget.water.name")
        .description("widget.water.description")
        .supportedFamilies([
            .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

private struct WaterWidgetView: View {
    let values: WaterWidgetValues
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(WidgetLink.water.url)
            .containerBackground(for: .widget) {
                WaterWidgetArt(progress: values.progress)
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                WaterLockCircle(values: values)
            }
        case .accessoryRectangular:
            WaterLockRectangle(values: values) { face in
                Button(intent: LogGlassIntent()) { face }
                    .buttonStyle(.plain)
                    .disabled(!values.canAdd)
            }
        case .accessoryInline:
            Label(values.countText, systemImage: values.container.isPlainGlass ? "drop.fill" : "waterbottle.fill")
        case .systemMedium:
            WaterWidgetMedium(values: values, add: addButton)
        default:
            WaterWidgetSmall(values: values, add: addButton)
        }
    }

    private func addButton(_ face: WaterAddFace) -> some View {
        Button(intent: LogGlassIntent()) { face }
            .buttonStyle(.plain)
            .disabled(!values.canAdd)
    }
}
