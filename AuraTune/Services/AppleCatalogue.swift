import Foundation

/// What Apple's catalogue knows about the release a song is on.
struct SongRelease: Codable, Equatable {
    var artwork: String?
    var album: String?
    var year: String?
    var genre: String?
    /// The song's page on Apple Music.
    var page: String?
    var resolvedAt: Date
}

/// Apple's open music catalogue, the iTunes Search API. It needs no key and no
/// account, and its limit counts for one connection instead of for everybody
/// who uses the app.
final class AppleCatalogue: SongCatalogue {
    static let shared = AppleCatalogue()

    let name = "Apple"
    let exploresGenres = false
    let songsPerArtistToChooseFrom = 5

    struct Item: Decodable {
        let trackName: String?
        let artistName: String?
        let artistId: Int?
        let collectionName: String?
        let collectionArtistName: String?
        let releaseDate: String?
        let primaryGenreName: String?
        let trackExplicitness: String?
        let artworkUrl100: String?
        let trackViewUrl: String?

        /// On a compilation the album belongs to somebody else.
        var isOnCompilation: Bool { collectionArtistName != nil }

        var release: SongRelease {
            SongRelease(
                artwork: artworkUrl100,
                album: collectionName,
                year: releaseDate.map { String($0.prefix(4)) },
                genre: primaryGenreName,
                page: trackViewUrl,
                resolvedAt: Date()
            )
        }
    }

    private enum Field: String {
        case artist = "artistTerm"
        case composer = "composerTerm"
    }

    private struct SearchResponse: Decodable {
        let results: [Item]
    }

    // Apple accepts roughly 20 requests a minute. Covers leave some of them to
    // the searches somebody is waiting for.
    private let windowLength: TimeInterval = 60
    private let windowLimit = 20
    private let requestsKeptForSongs = 8
    private let refusalPause: TimeInterval = 60

    /// Of an artist's songs this many count as the best-known ones.
    private let firstPage = 15

    /// Artists that Apple files under another name than Spotify does.
    private static let namesAtApple = [
        "Damian Marley": "Damian \"Jr. Gong\" Marley",
        "Halil Sezai": "Halil Sezai Paracıkoğlu",
        "Koffee": "Original Koffee",
        "Ms. Lauryn Hill": "Lauryn Hill"
    ]

    // Measured with a clock that a changed system time does not move. The
    // system uptime would need a reason in the app's privacy manifest.
    private let start = ContinuousClock.now
    private var requestTimes: [TimeInterval] = []
    private var pausedUntil: TimeInterval = 0

    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        session = URLSession(configuration: configuration)
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[AppleCatalogue] \(message)")
        #endif
    }

    // MARK: - Finding songs

    func prepare() async throws {
        guard pausedUntil <= elapsed else { throw CatalogueError.rateLimited }
    }

    func tracks(for search: CatalogueSearch) async throws -> [CatalogueTrack] {
        guard case .artist(let artist) = search.subject else { return [] }
        // Recordings of a composer's works are filed under who plays them.
        let isComposer = GenreCatalogue.isComposer(artist)

        let items = try await songs(by: artist, field: isComposer ? .composer : .artist)
        let tracks = withoutNamesakes(items.compactMap { item -> CatalogueTrack? in
            guard let title = item.trackName, let performer = item.artistName,
                  item.artworkUrl100 != nil, !item.isOnCompilation else { return nil }

            let artists = Self.names(in: performer, wanted: isComposer ? nil : artist)
            guard isComposer
                ? Self.isWork(by: artist, item)
                : artists.prefix(2).contains(artist) else { return nil }

            return CatalogueTrack(
                title: TurkishSpelling.restored(title),
                artists: artists,
                // Apple also gives numbers to pairs like "Macklemore & Ryan Lewis".
                artistID: artists == [artist] ? item.artistId.map(String.init) : nil,
                album: item.collectionName,
                // "cleaned" marks the censored cut of an explicit song.
                isExplicit: (item.trackExplicitness ?? "notExplicit") != "notExplicit",
                details: SongDetails(release: item.release)
            )
        })

        let others = tracks.dropFirst(firstPage)
        return search.page > 0 && !others.isEmpty ? Array(others) : Array(tracks.prefix(firstPage))
    }

    /// The artist's songs in the listener's country, or in the US where Apple
    /// has no music store.
    private func songs(by artist: String, field: Field) async throws -> [Item] {
        for storefront in [Locale.current.region?.identifier, "US"].compactMap({ $0 }) {
            guard waitingTime() <= 0 else { throw CatalogueError.rateLimited }
            do {
                if let items = try await request(artist, field: field, storefront: storefront, limit: 50) {
                    return items
                }
            } catch let error as URLError where error.code == .timedOut {
                // Waiting again for every search would use up the time the
                // other sources need.
                pausedUntil = elapsed + refusalPause
                throw CatalogueError.unreachable
            }
        }
        throw CatalogueError.badResponse
    }

    /// Apple finds a composer's name on every track of an album that has one
    /// piece by them. What is really theirs nearly always says so.
    private static func isWork(by composer: String, _ item: Item) -> Bool {
        let name = SongFilter.words(composer)
        let surname = name.split(separator: " ").last.map(String.init) ?? name
        let about = " \(SongFilter.words("\(item.trackName ?? "") | \(item.collectionName ?? "")")) "
        return about.contains(" \(surname) ") || SongFilter.words(item.artistName ?? "").contains(name)
    }

    /// The performers in "Murda & Ezhel". The wanted one comes back in our
    /// spelling and in one piece, even with an ampersand in the name.
    private static func names(in performer: String, wanted: String?) -> [String] {
        var performers = performer
            .replacingOccurrences(of: " & ", with: ", ")
            .components(separatedBy: ", ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let wanted else { return performers }

        let keys = [wanted, namesAtApple[wanted] ?? wanted].map { nameKey($0) }
        for first in performers.indices {
            for last in first..<performers.count
            where keys.contains(nameKey(performers[first...last].joined(separator: " "))) {
                performers.replaceSubrange(first...last, with: [wanted])
                return performers
            }
        }
        return performers
    }

    /// Leaves out "the" and "and": what is "Commodores" or "KC & The Sunshine
    /// Band" to us is "The Commodores" and "KC and the Sunshine Band" to Apple.
    private static func nameKey(_ name: String) -> String {
        SongFilter.words(name)
            .split(separator: " ")
            .filter { $0 != "the" && $0 != "and" }
            .joined()
    }

    // MARK: - Single songs

    func hasSong(title: String, artist: String) async -> Bool? {
        for storefront in storefronts(for: "\(title) \(artist)") {
            guard waitingTime() <= 0 else { return nil }
            do {
                if try await song(title: title, artist: artist, storefront: storefront) != nil { return true }
            } catch {
                debugLog("Looking up a song failed. error=\(error.localizedDescription)")
                return nil
            }
        }
        return false
    }

    /// The song in one country's catalogue, or nil when it is not there.
    func song(
        title: String,
        artist: String,
        storefront: String,
        using session: URLSession? = nil
    ) async throws -> Item? {
        let wantedTitle = SongMatch.searchTitle(title)
        let artists = SongMatch.artistNames(artist)
        guard !wantedTitle.isEmpty else { return nil }

        let items = try await request(
            "\(artists.first ?? "") \(wantedTitle)",
            storefront: storefront,
            limit: 10,
            using: session
        )
        return Self.bestMatch(in: items ?? [], title: title, artists: artists)
    }

    /// Where to look for a song: the listener's country first, because that is
    /// where its page has to open.
    func storefronts(for text: String) -> [String] {
        let turkishLetters = CharacterSet(charactersIn: "çğıöşüÇĞİÖŞÜ")
        let looksTurkish = text.rangeOfCharacter(from: turkishLetters) != nil
        let prefersTurkish = looksTurkish || LanguageManager.shared.currentLanguage == "tr"

        var seen = Set<String>()
        return ([Locale.current.region?.identifier] + (prefersTurkish ? ["TR", "US"] : ["US", "TR"]))
            .compactMap { $0 }
            .filter { seen.insert($0).inserted }
    }

    /// The result that is really this song. A wrong cover is worse than a
    /// generated one, so either the title or an artist has to match exactly
    /// and the other one at least in whole words.
    private static func bestMatch(in items: [Item], title: String, artists: [String]) -> Item? {
        let wantedTitle = SongMatch.searchTitle(title)
        var best: (item: Item, score: Int)?

        for item in items {
            guard let artwork = item.artworkUrl100, !artwork.isEmpty,
                  let name = item.trackName,
                  let performer = item.artistName,
                  SongFilter.isRealRecording(title: name, artist: performer, album: item.collectionName)
            else { continue }

            let titleGrade = SongMatch.grade(SongMatch.searchTitle(name), wantedTitle)
            let artistGrade = artists.isEmpty ? .partial : SongMatch.grade(performer, anyOf: artists)
            guard titleGrade != .none, artistGrade != .none,
                  titleGrade == .exact || artistGrade == .exact else { continue }

            var score = (titleGrade == .exact ? 20 : 10) + (artistGrade == .exact ? 5 : 0)
            if SongMatch.isSameVersion(name, title) { score += 3 }
            // The original release tells more about a song than a compilation.
            if item.isOnCompilation { score -= 2 }

            if score > (best?.score ?? 0) { best = (item, score) }
        }
        return best?.item
    }

    // MARK: - Requests

    /// Seconds since this service started.
    private var elapsed: TimeInterval {
        let parts = start.duration(to: .now).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    /// Seconds until Apple may be asked again. Covers wait a little earlier, so
    /// a search for songs always gets through.
    func waitingTime(isForCover: Bool = false) -> TimeInterval {
        let now = elapsed
        requestTimes.removeAll { now - $0 >= windowLength }

        var wait = max(0, pausedUntil - now)
        let limit = isForCover ? windowLimit - requestsKeptForSongs : windowLimit
        if requestTimes.count >= limit {
            wait = max(wait, windowLength - (now - requestTimes[requestTimes.count - limit]))
        }
        return wait
    }

    /// Nil when Apple has no music store in that country.
    private func request(
        _ term: String,
        field: Field? = nil,
        storefront: String,
        limit: Int,
        using session: URLSession? = nil
    ) async throws -> [Item]? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        var queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "country", value: storefront)
        ]
        if let field { queryItems.append(URLQueryItem(name: "attribute", value: field.rawValue)) }
        components?.queryItems = queryItems
        // A bare plus reads as a space: "Florence + The Machine".
        let encodedQuery = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encodedQuery
        guard let url = components?.url else { throw URLError(.badURL) }

        requestTimes.append(elapsed)
        let (data, response) = try await (session ?? self.session).data(from: url)

        switch (response as? HTTPURLResponse)?.statusCode ?? -1 {
        case 200:
            guard let answer = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
                throw CatalogueError.badResponse
            }
            return answer.results
        case 400:
            return nil
        case 403, 429:
            pausedUntil = elapsed + refusalPause
            throw CatalogueError.rateLimited
        default:
            throw CatalogueError.badResponse
        }
    }
}
