import Foundation

/// What the app and its widgets tell each other, as small files in their shared
/// container. Every file has one writer: the app writes what is shown, the widget
/// only counts the glasses that were tapped on it. So neither can undo the other.
nonisolated enum WidgetStore {
    static let appGroup = "group.com.auratune.app"

    enum Kind {
        static let water = "AuraTuneWater"
        static let daily = "AuraTuneDaily"
    }

    private static let waterFile = "water.json"
    private static let glassLogFile = "widget-glasses.json"
    private static let dailyFile = "daily.json"

    private static let folder: URL = {
        let files = FileManager.default
        let root = files.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = root.appendingPathComponent("Widgets", isDirectory: true)
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    static let coverFolder: URL = {
        let url = folder.appendingPathComponent("Covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static var water: WaterWidgetState? { read(waterFile) }
    static var glassLog: WidgetGlassLog { read(glassLogFile) ?? WidgetGlassLog() }
    static var daily: DailyWidgetState? { read(dailyFile) }

    /// - Returns: whether anything changed, so widgets are only redrawn when needed.
    static func save(_ state: WaterWidgetState) -> Bool {
        guard state != water else { return false }
        return write(state, to: waterFile)
    }

    static func save(_ state: DailyWidgetState?) -> Bool {
        guard state != daily else { return false }
        guard let state else {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(dailyFile))
            return true
        }
        return write(state, to: dailyFile)
    }

    /// Called by the widget's button.
    static func logGlassFromWidget(now: Date = Date()) {
        let state = water ?? WaterWidgetState()
        var log = glassLog
        guard state.glasses(on: now, log: log) < state.maximumGlasses else { return }
        if !Calendar.current.isDate(log.day, inSameDayAs: now) {
            log = WidgetGlassLog(day: now, count: 0)
        }
        log.count += 1
        _ = write(log, to: glassLogFile)
    }

    private static func read<Value: Decodable>(_ name: String) -> Value? {
        (try? Data(contentsOf: folder.appendingPathComponent(name)))
            .flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func write<Value: Encodable>(_ value: Value, to name: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? data.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil
    }
}

/// The glasses tapped on the widget on one day, whether the app has seen them or not.
nonisolated struct WidgetGlassLog: Codable, Equatable {
    var day = Date.distantPast
    var count = 0

    func count(on date: Date) -> Int {
        Calendar.current.isDate(day, inSameDayAs: date) ? count : 0
    }
}

nonisolated struct WaterWidgetState: Codable, Equatable {
    var isEnglish = false
    var goalGlasses = 8
    var maximumGlasses = 13
    var glasses = 0
    var day = Date.distantPast
    /// The part of the widget's own count that `glasses` already contains.
    var absorbed = WidgetGlassLog()
    /// Minutes of the day at which a reminder arrives; empty when they are off.
    var reminderMinutes: [Int] = []

    func glasses(on date: Date, log: WidgetGlassLog) -> Int {
        let known = Calendar.current.isDate(day, inSameDayAs: date) ? glasses : 0
        return known + max(0, log.count(on: date) - absorbed.count(on: date))
    }

    func nextReminder(after date: Date) -> Date? {
        let start = Calendar.current.startOfDay(for: date)
        return reminderMinutes
            .compactMap { Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: start) }
            .first { $0 > date }
    }
}

nonisolated struct DailyWidgetState: Codable, Equatable {
    struct Song: Codable, Equatable {
        /// From when on it is the song of the day: when its notification arrives.
        var date: Date
        var title: String
        var artist: String
        var message: String
        /// File name in `WidgetStore.coverFolder`; nil until the cover is there.
        var cover: String?
        var base: UInt32
        var blobs: [UInt32]
    }

    var isEnglish = false
    var platform = "Spotify"
    var songs: [Song] = []

    func song(at date: Date) -> Song? {
        songs.last { $0.date <= date } ?? songs.first
    }
}

/// Where a tap on a widget leads.
nonisolated enum WidgetLink: String {
    case water = "auratune://water"
    case daily = "auratune://daily"
    case playDaily = "auratune://daily/play"

    var url: URL { URL(string: rawValue)! }
}
