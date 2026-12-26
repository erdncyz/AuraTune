import Foundation

/// What the iPhone shows on the watch, sent whenever it changes.
nonisolated struct WatchState: Codable, Equatable, Sendable {
    struct Friend: Codable, Equatable, Identifiable, Hashable, Sendable {
        var id: String
        var name: String
        var emoji: String?
        /// Nil when this friend does not share water.
        var glasses: Int?
        var goal: Int?
        var latestLike: String?
    }

    /// What one tap logs when it is not the classic glass.
    struct Bottle: Codable, Equatable, Sendable {
        /// "750 ml", already worded in the app language, like `logTitle`.
        var amount: String
        var logTitle: String
        var millilitres: Int
        var drunk: Int
        var goal: Int
        var maximum: Int
    }

    struct Song: Codable, Equatable, Sendable {
        var title: String
        var artist: String
    }

    var isEnglish = false
    var isSignedIn = false
    var glasses = 0
    var goal = 8
    var day = Date.distantPast
    /// Nil for the classic glass, and from an iPhone app that does not know bottles.
    var bottle: Bottle?
    var song: Song?
    var friends: [Friend] = []
}

/// What the watch asks the iPhone to do.
nonisolated struct WatchCommand: Codable, Sendable {
    enum Kind: String, Codable, Sendable {
        case logGlass, remindWater, sendSong
    }

    var kind: Kind
    var friend: String?
    /// How much `logGlass` adds: what the watch showed when it was tapped. Nil is a glass.
    var millilitres: Int?
    /// A command that waited too long for the iPhone is dropped.
    var sentAt = Date()
}

nonisolated struct WatchReply: Codable, Sendable {
    var isDone: Bool
    /// Already worded in the app language.
    var message: String
}

nonisolated enum WatchCoding {
    static let key = "data"

    static func pack<Value: Encodable>(_ value: Value) -> [String: Any] {
        (try? JSONEncoder().encode(value)).map { [key: $0] } ?? [:]
    }

    static func unpack<Value: Decodable>(_ type: Value.Type, from message: [String: Any]) -> Value? {
        (message[key] as? Data).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
