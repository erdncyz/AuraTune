import Foundation

/// What the app and its widgets tell each other, as small files in their shared
/// container. Every file has one writer: the app writes what is shown, the widget
/// only adds up the water that was tapped on it. So neither can undo the other.
nonisolated enum WidgetStore {
    static let appGroup = "group.com.auratune.app"

    enum Kind {
        static let water = "AuraTuneWater"
        static let daily = "AuraTuneDaily"
    }

    private static let waterFile = "water.json"
    private static let waterLogFile = "widget-glasses.json"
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
    static var waterLog: WidgetWaterLog { read(waterLogFile) ?? WidgetWaterLog() }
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
    static func logContainerFromWidget(now: Date = Date()) {
        let state = water ?? WaterWidgetState()
        var log = waterLog
        guard state.canAdd(on: now, log: log) else { return }
        if !Calendar.current.isDate(log.day, inSameDayAs: now) {
            log = WidgetWaterLog(day: now)
        }
        log.millilitres += state.container.millilitres
        _ = write(log, to: waterLogFile)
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

/// The water tapped on the widget on one day, whether the app has seen it or not.
nonisolated struct WidgetWaterLog: Codable, Equatable {
    var day = Date.distantPast
    var millilitres = 0

    func millilitres(on date: Date) -> Int {
        Calendar.current.isDate(day, inSameDayAs: date) ? millilitres : 0
    }
}

nonisolated extension WidgetWaterLog {
    private enum OldKeys: String, CodingKey { case count }

    /// Up to 1.8 the log counted glasses. Read as empty, today's would be added again.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let glasses = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent(Int.self, forKey: .count) ?? 0
        self.init(
            day: try values.decode(Date.self, forKey: .day),
            millilitres: try values.decodeIfPresent(Int.self, forKey: .millilitres)
                ?? glasses * WaterContainer.glassMillilitres
        )
    }
}

nonisolated struct WaterWidgetState: Codable, Equatable {
    var isEnglish = false
    var container = WaterContainer()
    var goalMillilitres = 2000
    var maximumMillilitres = 3250
    var millilitres = 0
    var day = Date.distantPast
    /// The part of the widget's own log that `millilitres` already contains.
    var absorbed = WidgetWaterLog()
    /// Minutes of the day at which a reminder arrives; empty when they are off.
    var reminderMinutes: [Int] = []

    func millilitres(on date: Date, log: WidgetWaterLog) -> Int {
        let known = Calendar.current.isDate(day, inSameDayAs: date) ? millilitres : 0
        return known + max(0, log.millilitres(on: date) - absorbed.millilitres(on: date))
    }

    func canAdd(on date: Date, log: WidgetWaterLog) -> Bool {
        millilitres(on: date, log: log) + container.millilitres <= maximumMillilitres
    }

    func nextReminder(after date: Date) -> Date? {
        let start = Calendar.current.startOfDay(for: date)
        return reminderMinutes
            .compactMap { Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: start) }
            .first { $0 > date }
    }
}

nonisolated extension WaterWidgetState {
    private enum OldKeys: String, CodingKey { case goalGlasses, maximumGlasses, glasses }

    /// Also reads what 1.8 wrote, which counted glasses, until the app is opened again.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: OldKeys.self)
        func amount(_ key: CodingKeys, _ oldKey: OldKeys) throws -> Int {
            try values.decodeIfPresent(Int.self, forKey: key)
                ?? old.decode(Int.self, forKey: oldKey) * WaterContainer.glassMillilitres
        }
        self.init(
            isEnglish: try values.decode(Bool.self, forKey: .isEnglish),
            container: try values.decodeIfPresent(WaterContainer.self, forKey: .container) ?? WaterContainer(),
            goalMillilitres: try amount(.goalMillilitres, .goalGlasses),
            maximumMillilitres: try amount(.maximumMillilitres, .maximumGlasses),
            millilitres: try amount(.millilitres, .glasses),
            day: try values.decode(Date.self, forKey: .day),
            absorbed: try values.decode(WidgetWaterLog.self, forKey: .absorbed),
            reminderMinutes: try values.decode([Int].self, forKey: .reminderMinutes)
        )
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
