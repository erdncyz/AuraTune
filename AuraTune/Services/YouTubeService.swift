import Foundation

/// Finds the video of a song, so that YouTube Music opens the song itself and
/// not a list of results.
final class YouTubeService {
    static let shared = YouTubeService()

    struct Video: Equatable {
        let id: String
        let title: String
        let channel: String
    }

    enum YouTubeError: LocalizedError {
        case missingAPIKey
        /// No more searches for now: the daily quota is used up or the key was refused.
        case paused
        case badResponse

        var errorDescription: String? {
            switch self {
            case .missingAPIKey: return "The YouTube API key is missing."
            case .paused: return "YouTube takes no searches at the moment."
            case .badResponse: return "YouTube returned an invalid response."
            }
        }
    }

    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            struct ItemID: Decodable {
                let videoId: String?
            }

            struct Snippet: Decodable {
                let title: String?
                let channelTitle: String?
            }

            let id: ItemID
            let snippet: Snippet
        }

        let items: [Item]?
    }

    private let pauseKey = "youTube.pausedUntil"
    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 8
        session = URLSession(configuration: configuration)
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[YouTubeService] \(message)")
        #endif
    }

    // MARK: - Search

    /// The video of the song, or nil when none is clearly this song.
    ///
    /// Google allows the app 100 searches a day, for all listeners together, so
    /// this is only for a song somebody wants to hear right now.
    func videoID(title: String, artist: String) async throws -> String? {
        let key = Secrets.youtubeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw YouTubeError.missingAPIKey }
        if let pausedUntil = UserDefaults.standard.object(forKey: pauseKey) as? Date, Date() < pausedUntil {
            throw YouTubeError.paused
        }

        let names = SongMatch.artistNames(artist).prefix(2).joined(separator: " ")
        let videos = try await search("\(names) \(SongFilter.displayTitle(title))", key: key)
        let match = Self.bestVideo(in: videos, title: title, artist: artist)
        debugLog("\(videos.count) results for \(title) → \(match.map { "\($0.title) | \($0.channel)" } ?? "none fits")")
        return match?.id
    }

    private func search(_ query: String, key: String) async throws -> [Video] {
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/search")
        var queryItems = [
            URLQueryItem(name: "part", value: "snippet"),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "video"),
            // 10 is music.
            URLQueryItem(name: "videoCategoryId", value: "10"),
            URLQueryItem(name: "maxResults", value: "15"),
            URLQueryItem(name: "fields", value: "items(id/videoId,snippet(title,channelTitle))"),
            URLQueryItem(name: "key", value: key)
        ]
        // Only videos that play in the listener's country.
        if let region = Locale.current.region?.identifier, region.count == 2 {
            queryItems.append(URLQueryItem(name: "regionCode", value: region))
        }
        components?.queryItems = queryItems
        // A bare plus reads as a space: "Florence + The Machine".
        let encodedQuery = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encodedQuery
        guard let url = components?.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        // Lets the key be restricted to this app in the Google Cloud console.
        request.setValue(Bundle.main.bundleIdentifier, forHTTPHeaderField: "X-Ios-Bundle-Identifier")

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            try handleRefusal(status: status, body: String(data: data, encoding: .utf8) ?? "")
        }
        guard let answer = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
            throw YouTubeError.badResponse
        }

        return (answer.items ?? []).compactMap { item in
            guard let id = item.id.videoId, let title = item.snippet.title else { return nil }
            return Video(
                id: id,
                title: Self.plainText(title),
                channel: Self.plainText(item.snippet.channelTitle ?? "")
            )
        }
    }

    /// Remembers a refusal, so the next taps do not wait for the same answer.
    private func handleRefusal(status: Int, body: String) throws -> Never {
        debugLog("Search failed. status=\(status), body=\(body.prefix(300))")
        guard status == 400 || status == 403 || status == 429 else { throw YouTubeError.badResponse }

        let text = body.lowercased()
        let pauseEnd: Date
        if text.contains("per minute") || text.contains("perminute") {
            pauseEnd = Date().addingTimeInterval(60)
        } else if status == 429 || text.contains("quota") {
            pauseEnd = Self.nextQuotaReset(after: Date())
        } else {
            // A refused key will not start working by itself any time soon.
            pauseEnd = Date().addingTimeInterval(6 * 60 * 60)
        }
        UserDefaults.standard.set(pauseEnd, forKey: pauseKey)
        throw YouTubeError.paused
    }

    /// Google starts a new day at midnight in California.
    static func nextQuotaReset(after date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return calendar.nextDate(
            after: date,
            matching: DateComponents(hour: 0, minute: 0),
            matchingPolicy: .nextTime
        ) ?? date.addingTimeInterval(24 * 60 * 60)
    }

    /// Titles come with HTML escapes: "Don&#39;t Stop Me Now".
    private static func plainText(_ value: String) -> String {
        [("&#39;", "'"), ("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
            .reduce(value) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    // MARK: - Choosing

    /// Words that say nothing against a video.
    private static let harmlessWords: Set<String> = [
        "official", "resmi", "orijinal", "original", "audio", "ses", "video", "videosu", "videoklip",
        "klip", "klibi", "clip", "music", "muzik", "song", "sarki", "sarkisi", "lyric", "lyrics", "sozleri",
        "sozlu", "sozler", "altyazili", "hd", "hq", "uhd", "4k", "8k", "1080p", "720p", "60fps",
        "remaster", "remastered", "remasterize", "version", "versiyon", "versiyonu", "stereo", "mono", "album",
        "single", "full", "high", "quality", "kaliteli", "feat", "ft", "featuring", "by", "the", "and",
        "ve", "with", "from", "visualizer", "visualiser", "m", "v", "mv", "topic", "vevo"
    ]

    /// Words that, next to the title, mark something else than the recording:
    /// other people's versions, altered copies, lessons, trailers.
    private static let foreignPhrases = [
        "acoustic", "akustik", "konser", "konseri", "concert", "session", "sessions", "performance",
        "performans", "performansi", "unplugged", "revisited", "reverb", "reverbed", "loop", "hour",
        "hours", "saat", "saatlik", "extended", "mashup", "mash up", "mix", "medley", "potpori", "piano",
        "piyano", "guitar", "gitar", "bass", "drum", "drums", "davul", "baglama", "ney", "keman",
        "violin", "tutorial", "lesson", "ders", "dersi", "nasil calinir", "chords", "akor", "akorlari",
        "nota", "notalari", "transcription", "reaction", "tepki", "teaser", "trailer", "fragman",
        "shorts", "tiktok", "parodi", "parody", "ai", "yapay zeka", "8 bit", "lofi", "lo fi",
        "type beat", "kamera arkasi", "making of", "behind the scenes", "interview", "roportaj",
        "full album", "playlist", "vs", "bootleg", "edit", "flip", "bardcore", "choir", "koro"
    ]

    private static let officialSuffixes = [
        "vevo", "official", "resmi", "music", "muzik", "band", "officialchannel", "tv"
    ]

    /// The names of record labels usually contain one of these.
    private static let labelWords: Set<String> = [
        "muzik", "music", "plak", "yapim", "records", "recordings", "production", "productions"
    ]

    /// The video that is this song: from the artist's own channel if there is
    /// one, else the clearest of the others, preferably the label's. Nil leaves
    /// the choice to the listener, who then sees the search results.
    static func bestVideo(in videos: [Video], title: String, artist: String) -> Video? {
        let wantedTitle = SongFilter.words(SongMatch.searchTitle(title))
        let artists = SongMatch.artistNames(artist).map { SongFilter.words($0) }.filter { !$0.isEmpty }
        guard !wantedTitle.isEmpty, !artists.isEmpty else { return nil }

        // "Toprak Yağmura (Akustik)" should be the acoustic version.
        var wantedNotes = Self.wordSet(SongFilter.words(title))
        wantedNotes.subtract(Self.wordSet(wantedTitle))
        wantedNotes.subtract(Self.wordSet(artists.joined(separator: " ")))
        wantedNotes.subtract(harmlessWords)

        var best: (video: Video, score: Int)?

        for (rank, video) in videos.enumerated() {
            let name = SongFilter.words(video.title)
            guard let rest = remainder(of: name, without: wantedTitle, artists: artists) else { continue }

            let isTopic = video.channel.hasSuffix(" - Topic")
            let isOfficial = isChannel(video.channel, of: artists)
            guard isOfficial || artists.contains(where: { SongFilter.contains($0, in: name) }) else { continue }

            let restWords = rest.split(separator: " ").map(String.init)
            let unwanted = restWords.filter { !wantedNotes.contains($0) }.joined(separator: " ")
                .replacingOccurrences(of: "original mix", with: "")
            guard !SongFilter.marksAnotherVersion(unwanted),
                  !foreignPhrases.contains(where: { SongFilter.contains($0, in: unwanted) }) else { continue }

            // Hashtags and a label's own name are only decoration.
            let channelWords = Self.wordSet(SongFilter.words(video.channel))
            let isLabel = !channelWords.isDisjoint(with: labelWords)
            let decoration = Self.hashtagWords(in: video.title).union(isLabel ? channelWords : [])

            let unknown = Set(restWords)
                .subtracting(harmlessWords).subtracting(wantedNotes).subtracting(decoration)
                .filter { word in Int(word) == nil }
            guard unknown.count <= (isOfficial ? 6 : 3) else { continue }

            // Topic channels carry the album's own recording, which YouTube
            // Music shows as a song with its cover.
            var score = isOfficial ? 100 : 0
            if isTopic, isOfficial, unknown.isEmpty { score += 40 }
            if !isOfficial, isLabel || restWords.contains("official") { score += 10 }
            score += 25 * wantedNotes.intersection(restWords).count
            score -= 6 * unknown.count + rank

            if score > (best?.score ?? .min) { best = (video, score) }
        }
        return best?.video
    }

    private static func wordSet(_ text: String) -> Set<String> {
        Set(text.split(separator: " ").map(String.init))
    }

    private static func hashtagWords(in title: String) -> Set<String> {
        let tags = title.split(whereSeparator: \.isWhitespace).filter { $0.hasPrefix("#") }
        return wordSet(SongFilter.words(tags.joined(separator: " ")))
    }

    /// What a video's title says besides the song and its artist, or nil when
    /// it is not about the song.
    private static func remainder(of name: String, without title: String, artists: [String]) -> String? {
        // Artists go first, so that "Ali" is not found in the name of
        // Sabahattin Ali. Unless the title names them, as in "Sezen Aksu" by
        // Sezen Aksu.
        let titleNamesArtist = artists.contains { SongFilter.contains($0, in: title) }

        var rest = name
        if titleNamesArtist {
            guard let left = removing(title, from: rest) else { return nil }
            rest = left
        }
        for artist in artists { rest = removing(artist, from: rest) ?? rest }
        return titleNamesArtist ? rest : removing(title, from: rest)
    }

    /// The text without the first whole words that spell the phrase, wherever
    /// the spaces are: "herseyi yak" is "her seyi yak". Nil if it is not there.
    private static func removing(_ phrase: String, from text: String) -> String? {
        let words = text.split(separator: " ")
        let wanted = phrase.withoutSpaces

        for first in words.indices {
            var joined = ""
            for last in first..<words.endIndex {
                joined += words[last]
                if joined == wanted {
                    return (words[..<first] + words[(last + 1)...]).joined(separator: " ")
                }
                if joined.count >= wanted.count { break }
            }
        }
        return nil
    }

    /// "DumanVEVO", "Tarkan - Topic", "Queen Official"
    private static func isChannel(_ channel: String, of artists: [String]) -> Bool {
        var name = SongFilter.words(channel.replacingOccurrences(of: " - Topic", with: "")).withoutSpaces
        let wanted = artists.map(\.withoutSpaces)
        if wanted.contains(name) { return true }

        for suffix in officialSuffixes where name.hasSuffix(suffix) {
            name.removeLast(suffix.count)
            return wanted.contains(name)
        }
        return false
    }
}
