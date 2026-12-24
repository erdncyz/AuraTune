import Foundation

/// A catalogue of real songs to recommend from, such as Spotify's or Apple's.
protocol SongCatalogue: AnyObject {
    /// For the debug log.
    var name: String { get }
    /// Whether it can search for a genre as such, not only for artists.
    var exploresGenres: Bool { get }
    /// How many songs one artist may bring into a list to choose from. More
    /// songs from one artist take fewer searches.
    var songsPerArtistToChooseFrom: Int { get }

    /// Called once before a round of searches; throws when none could work.
    func prepare() async throws

    /// The songs that answer a search, best known first. If the search names an
    /// artist, only songs by them.
    func tracks(for search: CatalogueSearch) async throws -> [CatalogueTrack]

    /// Whether the song exists, or nil when the catalogue does not answer.
    func hasSong(title: String, artist: String) async -> Bool?
}

/// One search in a catalogue.
struct CatalogueSearch {
    enum Subject {
        case artist(String)
        /// Spotify's name for a genre.
        case genre(String)
    }

    let genre: String
    /// The genre has no scene in the chosen language, so this is the closest to it.
    let isNeighbour: Bool
    let subject: Subject
    /// 0 for the best-known songs, higher for the ones behind them.
    let page: Int
}

/// What a catalogue knows about a song besides its name.
struct SongDetails {
    var spotifyID: String? = nil
    var release: SongRelease? = nil
}

/// A search result that has not been judged yet.
struct CatalogueTrack {
    let title: String
    let artists: [String]
    /// The catalogue's own number for the artist that was searched for.
    var artistID: String? = nil
    let album: String?
    let isExplicit: Bool
    let details: SongDetails
}

/// A song that may be recommended, with the genre it was found for.
struct CatalogueSong {
    let title: String
    let artist: String
    let genre: String
    let isNeighbour: Bool
    let details: SongDetails
}

/// Why a catalogue has no songs to offer.
enum CatalogueError: LocalizedError {
    case missingCredentials
    case unauthorized
    case badResponse
    case noCandidates
    case rateLimited
    case unreachable

    var errorDescription: String? {
        switch self {
        case .missingCredentials: return "The catalogue's credentials are missing."
        case .unauthorized: return "The catalogue refused the credentials."
        case .badResponse: return "The catalogue returned an invalid response."
        case .noCandidates: return "The catalogue has no song that fits."
        case .rateLimited: return "The catalogue's rate limit is reached."
        case .unreachable: return "The catalogue does not answer."
        }
    }
}

// MARK: - Finding songs

extension SongCatalogue {
    /// Finds well-known, original songs for the listener's genres.
    ///
    /// The genres take turns and every search starts from another artist, so
    /// the songs differ from each other. When the artists run out before the
    /// places do, some of them get a second song. May return fewer than
    /// `count`, but never none: then it throws.
    func findSongs(
        genres: [String],
        songLanguagePreference: SongLanguagePreference,
        excluding: [SongSuggestion],
        count: Int,
        perArtist: Int = 1
    ) async throws -> [CatalogueSong] {
        try await prepare()
        var plan = CataloguePlan(
            genres: genres,
            preference: songLanguagePreference,
            recentArtists: Set(excluding.prefix(30).map { SongFilter.artistKey($0.artist) }),
            exploresGenres: exploresGenres
        )
        var usedSongs = Set(excluding.map { SongFilter.matchKey(title: $0.title, artist: $0.artist) })
        var songs: [CatalogueSong] = []
        var spare: [CatalogueSong] = []
        var searchesLeft = count / perArtist + 6
        var failure: Error = CatalogueError.noCandidates

        while songs.count < count, searchesLeft > 0, !failure.endsCatalogueSearch {
            try Task.checkCancellation()

            let missing = count - songs.count
            let searches = plan.next(min(searchesLeft, (missing + perArtist - 1) / perArtist))
            guard !searches.isEmpty else { break }
            searchesLeft -= searches.count

            for (search, result) in await run(searches) {
                switch result {
                case .failure(let error):
                    debugLog("Search failed. subject=\(search.subject), error=\(error.localizedDescription)")
                    failure = error

                case .success(let tracks):
                    let fitting = tracks.filter(isSuggestable).shuffled()
                    debugLog("Search \(search.subject) → \(fitting.count) of \(tracks.count) usable")

                    var taken = 0
                    for track in fitting {
                        let song = CatalogueSong(
                            title: SongFilter.displayTitle(track.title),
                            // Only the first two artists are shown with a song.
                            artist: track.artists.prefix(2).joined(separator: ", "),
                            genre: search.genre,
                            isNeighbour: search.isNeighbour,
                            details: track.details
                        )
                        guard taken < perArtist, songs.count < count else {
                            spare.append(song)
                            continue
                        }
                        guard usedSongs.insert(song.matchKey).inserted else { continue }
                        // A genre or a composer may bring back somebody who has had a turn.
                        let lead = SongFilter.artistKey(song.artist)
                        guard search.isAbout(lead) || plan.claim(lead) else { continue }

                        songs.append(song)
                        taken += 1
                    }
                }
            }
        }

        guard !songs.isEmpty else { throw failure }

        // With less than half of the list another catalogue may do better.
        if songs.count > count / 2 {
            var artistsWithTwo = Set<String>()
            for song in spare.shuffled() where songs.count < count {
                let lead = SongFilter.artistKey(song.artist)
                guard !artistsWithTwo.contains(lead),
                      usedSongs.insert(song.matchKey).inserted else { continue }
                artistsWithTwo.insert(lead)
                songs.append(song)
            }
        }
        return songs
    }

    /// Runs the searches side by side and returns the results in their order.
    private func run(
        _ searches: [CatalogueSearch]
    ) async -> [(CatalogueSearch, Result<[CatalogueTrack], Error>)] {
        await withTaskGroup(of: (Int, Result<[CatalogueTrack], Error>).self) { group in
            for (index, search) in searches.enumerated() {
                group.addTask {
                    // The await stays out of the tuple: written inside it, the
                    // optimiser of Swift 6.4 loses the index in Release builds.
                    let result: Result<[CatalogueTrack], Error>
                    do {
                        result = .success(try await self.tracks(for: search))
                    } catch {
                        result = .failure(error)
                    }
                    return (index, result)
                }
            }

            var results: [Int: Result<[CatalogueTrack], Error>] = [:]
            for await (index, result) in group { results[index] = result }
            return searches.enumerated().compactMap { index, search in
                results[index].map { (search, $0) }
            }
        }
    }

    /// Different artists can have the same name. The one with the most songs to
    /// recommend is meant; the songs of the others are left out.
    func withoutNamesakes(_ tracks: [CatalogueTrack]) -> [CatalogueTrack] {
        let ids = tracks.filter(isSuggestable).compactMap(\.artistID)
        let counts = Dictionary(ids.map { ($0, 1) }, uniquingKeysWith: +)
        let wanted = ids.max { counts[$0, default: 0] < counts[$1, default: 0] }
        return tracks.filter { $0.artistID == nil || $0.artistID == wanted }
    }

    private func isSuggestable(_ track: CatalogueTrack) -> Bool {
        let artists = track.artists.prefix(2)
        guard let lead = artists.first, !lead.isEmpty else { return false }

        return !track.isExplicit
            && !track.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            // Longer ones name every movement of a concerto and fill the card.
            && SongFilter.displayTitle(track.title).count <= 60
            && SongFilter.isLatin(track.title) && SongFilter.isLatin(lead)
            && SongFilter.isOriginalVersion(track.title)
            && !SongFilter.isSeasonal(title: track.title, album: track.album)
            && !UnsuitableSongs.contains(title: track.title, artists: track.artists)
            && SongFilter.isRealRecording(
                title: track.title,
                artist: artists.joined(separator: ", "),
                album: track.album
            )
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[\(name)] \(message)")
        #endif
    }
}

private extension CatalogueSong {
    var matchKey: String { SongFilter.matchKey(title: title, artist: artist) }
}

private extension CatalogueSearch {
    func isAbout(_ artistKey: String) -> Bool {
        guard case .artist(let artist) = subject else { return false }
        return SongFilter.artistKey(artist) == artistKey
    }
}

private extension Error {
    /// More searches would fail the same way.
    var endsCatalogueSearch: Bool {
        if stopsEverySource { return true }
        switch self as? CatalogueError {
        case .rateLimited, .unauthorized, .missingCredentials, .unreachable: return true
        case .badResponse, .noCandidates, nil: return false
        }
    }
}

// MARK: - Plan

/// Decides what to search for: the genres in turn, the language side the
/// listener chose and artists that have not come up lately.
private struct CataloguePlan {
    private let genres: [String]
    private let preference: SongLanguagePreference
    private let recentArtists: Set<String>
    private let exploresGenres: Bool
    private var usedArtists = Set<String>()
    private var turn = 0
    private var sides: [Bool] = []

    init(
        genres: [String],
        preference: SongLanguagePreference,
        recentArtists: Set<String>,
        exploresGenres: Bool
    ) {
        self.genres = genres.isEmpty ? ["Pop"] : genres.shuffled()
        self.preference = preference
        self.recentArtists = recentArtists
        self.exploresGenres = exploresGenres
    }

    /// False when the artist has already had a turn.
    mutating func claim(_ artistKey: String) -> Bool {
        usedArtists.insert(artistKey).inserted
    }

    mutating func next(_ count: Int) -> [CatalogueSearch] {
        var searches: [CatalogueSearch] = []
        var emptyTurns = 0
        while searches.count < count, emptyTurns < genres.count {
            if let search = nextSearch() {
                searches.append(search)
                emptyTurns = 0
            } else {
                emptyTurns += 1
            }
        }
        return searches
    }

    private mutating func nextSearch() -> CatalogueSearch? {
        let genre = genres[turn % genres.count]
        turn += 1

        let entry = GenreCatalogue.entry(for: genre)
        let isTurkish = takesTurkishSide(of: genre, entry: entry)
        let isNeighbour = isTurkish ? !entry.hasTurkishScene : GenreCatalogue.isTurkish(genre)

        if exploresGenres, !isTurkish, let filter = entry.spotifyGenre, Int.random(in: 0..<5) == 0 {
            return CatalogueSearch(
                genre: genre,
                isNeighbour: isNeighbour,
                subject: .genre(filter),
                page: Int.random(in: 0...4)
            )
        }

        let names = isTurkish ? entry.turkish : entry.international
        let unused = names.filter { !usedArtists.contains(SongFilter.artistKey($0)) }
        let fresh = unused.filter { !recentArtists.contains(SongFilter.artistKey($0)) }
        guard let artist = fresh.randomElement() ?? unused.randomElement() else { return nil }
        usedArtists.insert(SongFilter.artistKey(artist))

        return CatalogueSearch(
            genre: genre,
            isNeighbour: isNeighbour,
            subject: .artist(artist),
            // Mostly the best-known songs, now and then the ones behind them.
            page: Int.random(in: 0..<4) == 0 ? 1 : 0
        )
    }

    private mutating func takesTurkishSide(of genre: String, entry: GenreCatalogue.Entry) -> Bool {
        switch preference {
        case .turkish: return true
        case .english: return false
        case .random:
            if GenreCatalogue.isTurkish(genre) { return true }
            guard entry.hasTurkishScene else { return false }
            // Drawn in pairs, so both languages get their share.
            if sides.isEmpty { sides = [true, false].shuffled() }
            return sides.removeLast()
        }
    }
}
