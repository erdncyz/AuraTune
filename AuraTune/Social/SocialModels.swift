import FirebaseFirestore
import Foundation

struct SocialPerson: Identifiable, Equatable, Hashable {
    let id: String
    var username: String
    var name: String
    /// The picture: one of `SocialEmoji`, or nil for the initials.
    var emoji: String?

    init(id: String, username: String, name: String, emoji: String? = nil) {
        self.id = id
        self.username = username
        self.name = name
        self.emoji = emoji
    }

    /// The document friends see.
    var data: [String: String] {
        var data = ["username": username, "name": name]
        data["emoji"] = emoji
        return data
    }

    init?(id: String, data: [String: Any]?) {
        guard let username = data?["username"] as? String, let name = data?["name"] as? String else { return nil }
        // Only a known picture is drawn, whatever the document holds.
        let emoji = (data?["emoji"] as? String).flatMap { SocialEmoji.all.contains($0) ? $0 : nil }
        self.init(id: id, username: username, name: name, emoji: emoji)
    }

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "♪" : String(letters).uppercased()
    }
}

enum SocialEmoji {
    static let all = [
        "🦊", "🐼", "🐨", "🦁", "🐯", "🐸", "🐙", "🦄", "🐰", "🐻", "🐧", "🦉",
        "🐳", "🐬", "🦋", "🐝", "🦩", "🐢", "🌸", "🌻", "🌵", "🍀", "🌈", "🌙",
        "⭐️", "☀️", "🔥", "💧", "🌊", "❄️", "🎧", "🎸", "🎹", "🥁", "🎤", "🎺",
        "🍓", "🍑", "🥑", "🍋", "🍉", "🧁", "😎", "🥳", "🤓", "😇", "🤠", "👽",
        "🤖", "👻", "🚀", "🪐", "🏄", "🎨", "⚽️", "🏀", "💎", "👑", "💜", "🧡"
    ]
}

/// What a friend shares. A part they hide is nil.
struct SharedDay: Equatable {
    var glasses: Int?
    var goal: Int?
    var likes: [SongSuggestion]?

    init(glasses: Int? = nil, goal: Int? = nil, likes: [SongSuggestion]? = nil) {
        self.glasses = glasses
        self.goal = goal
        self.likes = likes
    }

    init(data: [String: Any], now: Date = Date()) {
        if data["showsWater"] as? Bool == true {
            // Their day, in their time zone: once it is over the count starts at zero.
            let isToday = (data["dayEnds"] as? Timestamp).map { $0.dateValue() > now } ?? false
            glasses = isToday ? (data["glasses"] as? Int ?? 0) : 0
            goal = max(1, data["goal"] as? Int ?? 8)
        }
        if data["showsLikes"] as? Bool == true {
            likes = (data["likes"] as? [[String: String]] ?? []).compactMap { song in
                guard let title = song["title"], !title.isEmpty else { return nil }
                return SongSuggestion(title: title, artist: song["artist"] ?? "", message: "")
            }
        }
    }
}

struct SocialNudge: Identifiable, Equatable {
    enum Kind: String {
        case water, song
    }

    let id: String
    let from: String
    let kind: Kind
    var song: SongSuggestion?
    let date: Date

    init(id: String, from: String, kind: Kind, song: SongSuggestion? = nil, date: Date) {
        self.id = id
        self.from = from
        self.kind = kind
        self.song = song
        self.date = date
    }

    init?(id: String, data: [String: Any]) {
        guard let from = data["from"] as? String,
              let kind = (data["kind"] as? String).flatMap(Kind.init(rawValue:)) else { return nil }
        self.init(id: id, from: from, kind: kind, date: (data["createdAt"] as? Timestamp)?.dateValue() ?? Date())
        if kind == .song, let title = data["title"] as? String {
            song = SongSuggestion(title: title, artist: data["artist"] as? String ?? "", message: "")
        }
    }
}

struct SocialFriendship {
    let other: String
    let status: String
    /// Whether this account asked.
    let isMine: Bool
    var acceptedAt: Date?
}

/// One row of the notification list.
struct SocialEvent: Identifiable, Equatable {
    enum Kind: Equatable {
        case water
        case song(SongSuggestion)
        case accepted
    }

    let id: String
    let person: SocialPerson
    let kind: Kind
    let date: Date
}

extension SocialEvent {
    init(nudge: SocialNudge, person: SocialPerson) {
        self.init(id: nudge.id, person: person, kind: nudge.song.map(Kind.song) ?? .water, date: nudge.date)
    }
}

struct SocialBlock: Identifiable, Equatable {
    /// The blocked account.
    let id: String
    let name: String
}

enum SocialReportReason: String, CaseIterable, Identifiable {
    case spam, harassment, name, other

    var id: String { rawValue }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .spam: return isEnglish ? "Too many notifications" : "Çok fazla bildirim"
        case .harassment: return isEnglish ? "Harassment" : "Taciz veya rahatsız etme"
        case .name: return isEnglish ? "Inappropriate name" : "Uygunsuz isim"
        case .other: return isEnglish ? "Something else" : "Başka bir neden"
        }
    }
}

enum SocialError: Error {
    case offline, notFound, yourself, alreadyFriends, alreadyAsked, usernameTaken, usernameInvalid, tooSoon, noSong, failed

    init(_ error: Error) {
        if let known = error as? SocialError { self = known; return }
        let error = error as NSError
        if error.domain == NSURLErrorDomain { self = .offline; return }
        guard error.domain == FirestoreErrorDomain else { self = .failed; return }
        switch error.code {
        case FirestoreErrorCode.unavailable.rawValue, FirestoreErrorCode.deadlineExceeded.rawValue: self = .offline
        default: self = .failed
        }
    }

    func message(isEnglish: Bool) -> String {
        switch self {
        case .offline: return isEnglish ? "No connection. Try again." : "Bağlantı yok. Tekrar dene."
        case .notFound: return isEnglish ? "Nobody has this username." : "Bu kullanıcı adında kimse yok."
        case .yourself: return isEnglish ? "That's you!" : "Bu sensin!"
        case .alreadyFriends: return isEnglish ? "You already follow each other." : "Zaten takipleşiyorsunuz."
        case .alreadyAsked: return isEnglish ? "Your request is waiting for an answer." : "İsteğin yanıt bekliyor."
        case .usernameTaken: return isEnglish ? "This username is taken." : "Bu kullanıcı adı alınmış."
        case .usernameInvalid:
            return isEnglish ? "Use 3–20 letters a–z, digits or _." : "3–20 karakter: a–z harfleri, rakam ya da _."
        case .tooSoon:
            return isEnglish ? "You just sent this. Try again in 15 minutes." : "Bunu az önce gönderdin. 15 dakika sonra tekrar dene."
        case .noSong: return isEnglish ? "Today's song isn't ready yet." : "Günün şarkısı henüz hazır değil."
        case .failed: return isEnglish ? "That didn't work. Try again." : "Olmadı. Tekrar dene."
        }
    }
}
