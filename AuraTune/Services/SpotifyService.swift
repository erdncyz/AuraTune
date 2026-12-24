import Foundation

/// Spotify's catalogue: finds songs to recommend and where a song opens.
final class SpotifyService: SongCatalogue {
    static let shared = SpotifyService()

    let name = "Spotify"
    let exploresGenres = true
    let songsPerArtistToChooseFrom = 3

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[SpotifyService] \(message)")
        #endif
    }

    private struct AccessToken {
        let value: String
        let expiresAt: Date

        var isValid: Bool {
            Date().addingTimeInterval(30) < expiresAt
        }
    }

    private struct TokenResponse: Decodable {
        let accessToken: String
        let tokenType: String
        let expiresIn: Int

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case tokenType = "token_type"
            case expiresIn = "expires_in"
        }
    }

    private struct SearchResponse: Decodable {
        struct TrackContainer: Decodable {
            let items: [Track]

            enum CodingKeys: String, CodingKey {
                case items
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                items = try container.decodeIfPresent([Track].self, forKey: .items) ?? []
            }
        }

        struct Track: Decodable {
            struct Artist: Decodable {
                let id: String?
                let name: String

                enum CodingKeys: String, CodingKey {
                    case id
                    case name
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    id = try container.decodeIfPresent(String.self, forKey: .id)
                    name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
                }
            }

            struct Album: Decodable {
                let name: String?
            }

            let id: String?
            let name: String
            let artists: [Artist]
            let album: Album?
            let explicit: Bool

            enum CodingKeys: String, CodingKey {
                case id
                case name
                case artists
                case album
                case explicit
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                id = try container.decodeIfPresent(String.self, forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
                artists = try container.decodeIfPresent([Artist].self, forKey: .artists) ?? []
                album = try container.decodeIfPresent(Album.self, forKey: .album)
                explicit = try container.decodeIfPresent(Bool.self, forKey: .explicit) ?? false
            }
        }

        let tracks: TrackContainer
    }

    private var cachedToken: AccessToken?
    private let requestTimeout: TimeInterval = 10
    /// Until when Spotify is left alone after it did not answer or asked for a pause.
    private var silentUntil = Date.distantPast
    /// The most results the search returns at once.
    private let pageSize = 10

    private init() {}

    // MARK: - Finding songs

    /// Gets the access token once, so searches that run side by side share it.
    func prepare() async throws {
        _ = try await accessToken()
    }

    func tracks(for search: CatalogueSearch) async throws -> [CatalogueTrack] {
        switch search.subject {
        case .artist(let artist):
            // The search also answers with names that only contain the artist's.
            let wanted = SongFilter.words(artist)
            let results = try await self.search(
                "artist:\"\(artist)\"",
                market: Locale.current.region?.identifier,
                page: search.page
            )
            return withoutNamesakes(results.compactMap { track in
                track.artists.prefix(2)
                    .first { SongFilter.words($0.name) == wanted }
                    .map { catalogueTrack(track, artistID: $0.id) }
            })

        case .genre(let genre):
            let year = Calendar(identifier: .gregorian).component(.year, from: Date())
            return try await self.search(
                "genre:\"\(genre)\" year:1965-\(year)",
                market: "US",
                page: search.page
            )
            .map { catalogueTrack($0) }
        }
    }

    private func catalogueTrack(_ track: SearchResponse.Track, artistID: String? = nil) -> CatalogueTrack {
        CatalogueTrack(
            title: track.name,
            artists: track.artists.map(\.name),
            artistID: artistID,
            album: track.album?.name,
            isExplicit: track.explicit,
            details: SongDetails(spotifyID: track.id)
        )
    }

    // MARK: - Single songs

    /// Spotify's ID of the song, or nil when it does not have the song.
    func trackID(title: String, artist: String) async throws -> String? {
        try await matchingTrack(title: title, artist: artist)?.id
    }

    func hasSong(title: String, artist: String) async -> Bool? {
        do {
            return try await matchingTrack(title: title, artist: artist) != nil
        } catch {
            debugLog("Looking up a song failed. error=\(error.localizedDescription)")
            return nil
        }
    }

    /// Searches for the exact names first and for the bare words after that.
    private func matchingTrack(title: String, artist: String) async throws -> SearchResponse.Track? {
        let plainTitle = SongMatch.searchTitle(title)
        let queries = [
            "track:\"\(plainTitle)\" artist:\"\(SongFilter.leadArtist(artist))\"",
            "\(plainTitle) \(artist)"
        ]

        for query in queries {
            let tracks = try await search(query, market: Locale.current.region?.identifier, page: 0)
            if let match = Self.bestMatch(in: tracks, title: title, artist: artist) { return match }
        }
        debugLog("No match for title=\(title), artist=\(artist)")
        return nil
    }

    private static func bestMatch(
        in tracks: [SearchResponse.Track],
        title: String,
        artist: String
    ) -> SearchResponse.Track? {
        let wantedTitle = SongMatch.searchTitle(title)
        let wantedArtists = SongMatch.artistNames(artist)

        let fitting = tracks.filter { track in
            SongMatch.grade(SongMatch.searchTitle(track.name), wantedTitle) == .exact
                && track.artists.contains { SongMatch.grade($0.name, anyOf: wantedArtists) != .none }
        }
        return fitting.first { SongMatch.isSameVersion($0.name, title) } ?? fitting.first
    }

    // MARK: - Requests

    /// Searches one market. Spotify does not serve every region, so where it
    /// does not, the search covers all of them.
    private func search(_ query: String, market: String?, page: Int) async throws -> [SearchResponse.Track] {
        let token = try await accessToken()
        let offset = page * pageSize

        var result = try await performSearchRequest(query: query, market: market, token: token, offset: offset)
        if result.statusCode == 400, market != nil {
            result = try await performSearchRequest(query: query, market: nil, token: token, offset: offset)
        }

        switch result.statusCode {
        case 200:
            do {
                return try JSONDecoder().decode(SearchResponse.self, from: result.data).tracks.items
            } catch {
                debugLog("Track decode failed. error=\(error.localizedDescription), body=\(errorBodySnippet(from: result.data))")
                throw CatalogueError.badResponse
            }
        case 401:
            cachedToken = nil
            throw CatalogueError.unauthorized
        case 429:
            throw CatalogueError.rateLimited
        default:
            debugLog("Search status=\(result.statusCode), body=\(errorBodySnippet(from: result.data))")
            throw CatalogueError.badResponse
        }
    }

    private func accessToken() async throws -> String {
        if let cachedToken, cachedToken.isValid {
            return cachedToken.value
        }

        let clientID = Secrets.spotifyClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientSecret = Secrets.spotifyClientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty, !clientSecret.isEmpty else {
            throw CatalogueError.missingCredentials
        }

        guard let url = URL(string: "https://accounts.spotify.com/api/token") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let credentials = "\(clientID):\(clientSecret)"
        guard let credentialData = credentials.data(using: .utf8) else {
            throw CatalogueError.unauthorized
        }
        request.setValue("Basic \(credentialData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        request.httpBody = "grant_type=client_credentials".data(using: .utf8)

        let (data, response) = try await send(request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard statusCode == 200 else {
            debugLog("Access token request failed with status=\(statusCode)")
            throw CatalogueError.unauthorized
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        let token = AccessToken(
            value: decoded.accessToken,
            expiresAt: Date().addingTimeInterval(Double(decoded.expiresIn))
        )
        cachedToken = token
        debugLog("Fetched new access token, expiresIn=\(decoded.expiresIn)s")
        return token.value
    }

    private func performSearchRequest(
        query: String,
        market: String?,
        token: String,
        offset: Int
    ) async throws -> (statusCode: Int, data: Data) {
        var components = URLComponents(string: "https://api.spotify.com/v1/search")
        var queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: "\(pageSize)"),
            URLQueryItem(name: "offset", value: "\(offset)")
        ]
        if let market, !market.isEmpty {
            queryItems.append(URLQueryItem(name: "market", value: market))
        }
        components?.queryItems = queryItems
        // A bare plus reads as a space: "Florence + The Machine".
        let encodedQuery = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encodedQuery

        guard let url = components?.url else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await send(request)
        return (statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1, data: data)
    }

    /// Waits for a silent Spotify only once. Waiting again for every search
    /// would use up the time the other sources need.
    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        guard Date() >= silentUntil else { throw CatalogueError.unreachable }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let answer = response as? HTTPURLResponse, answer.statusCode == 429 {
                let pause = answer.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 30
                silentUntil = Date().addingTimeInterval(min(max(pause, 1), 300))
            }
            return (data, response)
        } catch let error as URLError where error.code == .timedOut {
            silentUntil = Date().addingTimeInterval(60)
            throw CatalogueError.unreachable
        }
    }

    private func errorBodySnippet(from data: Data) -> String {
        let raw = String(data: data, encoding: .utf8) ?? "<non-utf8-body>"
        return String(raw.prefix(240))
    }
}
