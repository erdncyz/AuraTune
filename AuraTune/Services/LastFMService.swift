import Foundation

/// Selects real songs from Last.fm. AI is deliberately not used here; the
/// caller may enrich only the daily pick with an AI-written commentary.
final class LastFMService {
    static let shared = LastFMService()

    enum LastFMError: LocalizedError {
        case missingAPIKey
        case badResponse
        case noCandidates
        case rateLimited
        case subscriptionRequired

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "Last.fm API key is missing."
            case .badResponse:
                return "Last.fm returned an invalid response."
            case .noCandidates:
                return "Last.fm could not find a new song for the selected genres."
            case .rateLimited:
                return "Last.fm request limit was reached."
            case .subscriptionRequired:
                return "Last.fm requires a Pro subscription for this API key."
            }
        }
    }

    private enum RecommendationContext {
        case daily
        case mix
        case discover(mood: String)
    }

    private struct TopTracksResponse: Decodable {
        struct Tracks: Decodable {
            let track: [Track]
        }

        struct Track: Decodable {
            struct Artist: Decodable {
                let name: String
            }

            let name: String
            let artist: Artist
        }

        let tracks: Tracks
    }

    private struct APIErrorResponse: Decodable {
        let error: Int
        let message: String?
    }

    private struct Candidate {
        let title: String
        let artist: String
        let sourceTag: String

        var song: SongSuggestion {
            SongSuggestion(title: title, artist: artist, message: "")
        }
    }

    private let baseURL = "https://ws.audioscrobbler.com/2.0/"

    private init() {}

    func getDailySuggestion(
        genres: [String],
        songLanguagePreference: SongLanguagePreference,
        interfaceLanguage: String,
        excluding: [SongSuggestion]
    ) async throws -> SongSuggestion {
        let candidates = try await fetchCandidates(
            genres: genres,
            moodKey: nil,
            songLanguagePreference: songLanguagePreference,
            excluding: excluding,
            targetCount: 30
        )

        guard let candidate = pickCandidate(from: candidates, excluding: excluding) else {
            throw LastFMError.noCandidates
        }

        return makeSuggestion(
            from: candidate,
            context: .daily,
            interfaceLanguage: interfaceLanguage
        )
    }

    func getDailyMix(
        genres: [String],
        songLanguagePreference: SongLanguagePreference,
        interfaceLanguage: String,
        excluding: [SongSuggestion],
        count: Int
    ) async throws -> [SongSuggestion] {
        let candidates = try await fetchCandidates(
            genres: genres,
            moodKey: nil,
            songLanguagePreference: songLanguagePreference,
            excluding: excluding,
            targetCount: max(40, count * 10),
            minimumTagRequests: 3
        )
        let selected = selectDiverseCandidates(
            from: candidates,
            excluding: excluding,
            count: count
        )
        guard selected.count == count else { throw LastFMError.noCandidates }

        return selected.map {
            makeSuggestion(from: $0, context: .mix, interfaceLanguage: interfaceLanguage)
        }
    }

    func getDiscoverSuggestion(
        genres: [String],
        moodKey: String,
        moodLabel: String,
        songLanguagePreference: SongLanguagePreference,
        interfaceLanguage: String,
        excluding: [SongSuggestion]
    ) async throws -> SongSuggestion {
        let candidates = try await fetchCandidates(
            genres: genres,
            moodKey: moodKey,
            songLanguagePreference: songLanguagePreference,
            excluding: excluding,
            targetCount: 35
        )

        guard let candidate = pickCandidate(from: candidates, excluding: excluding) else {
            throw LastFMError.noCandidates
        }

        return makeSuggestion(
            from: candidate,
            context: .discover(mood: moodLabel),
            interfaceLanguage: interfaceLanguage
        )
    }

    private func fetchCandidates(
        genres: [String],
        moodKey: String?,
        songLanguagePreference: SongLanguagePreference,
        excluding: [SongSuggestion],
        targetCount: Int,
        minimumTagRequests: Int = 1
    ) async throws -> [Candidate] {
        let key = Secrets.lastFMAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw LastFMError.missingAPIKey }

        let excludedKeys = Set(excluding.map(\.stableKey))
        let queryTags = buildQueryTags(
            genres: genres,
            moodKey: moodKey,
            songLanguagePreference: songLanguagePreference
        )
        var candidates: [Candidate] = []
        var seenKeys = Set<String>()

        for (index, tag) in queryTags.enumerated() {
            if index > 0 {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }

            let page = Int.random(in: 1...3)
            let tracks = try await topTracks(for: tag, page: page, apiKey: key)
            for track in tracks {
                let title = track.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let artist = track.artist.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard isUsable(
                    title: title,
                    artist: artist,
                    songLanguagePreference: songLanguagePreference
                ) else { continue }

                let candidate = Candidate(title: title, artist: artist, sourceTag: tag)
                let stableKey = candidate.song.stableKey
                guard !excludedKeys.contains(stableKey), seenKeys.insert(stableKey).inserted else {
                    continue
                }

                candidates.append(candidate)
            }

            let requestedTagCount = index + 1
            if candidates.count >= targetCount && requestedTagCount >= minimumTagRequests {
                break
            }
        }

        guard !candidates.isEmpty else { throw LastFMError.noCandidates }
        return candidates
    }

    private func topTracks(for tag: String, page: Int, apiKey: String) async throws -> [TopTracksResponse.Track] {
        var components = URLComponents(string: baseURL)
        components?.queryItems = [
            URLQueryItem(name: "method", value: "tag.getTopTracks"),
            URLQueryItem(name: "tag", value: tag),
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "autocorrect", value: "1")
        ]

        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("AuraTune/1.0 (daily music recommendations)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
        if statusCode == 429 { throw LastFMError.rateLimited }

        // Last.fm reports API errors in the body, often with a 4xx status.
        if let apiError = try? JSONDecoder().decode(APIErrorResponse.self, from: data) {
            switch apiError.error {
            case 29: throw LastFMError.rateLimited
            case 33: throw LastFMError.subscriptionRequired
            default: throw LastFMError.badResponse
            }
        }
        guard statusCode == 200 else { throw LastFMError.badResponse }

        return try JSONDecoder().decode(TopTracksResponse.self, from: data).tracks.track
    }

    private func buildQueryTags(
        genres: [String],
        moodKey: String?,
        songLanguagePreference: SongLanguagePreference
    ) -> [String] {
        let sourceGenres = (genres.isEmpty ? ["Pop", "Rock", "Indie"] : genres).shuffled()
        let rawGenreTags = sourceGenres.flatMap { tagsForGenre($0) }
        let moodTags = moodKey.map(tagsForMood) ?? []
        let genreTags: [String]

        switch songLanguagePreference {
        case .turkish:
            genreTags = rawGenreTags.map(turkishTag)
        case .english:
            // Local Turkish genres are mapped to their broader international
            // equivalents before mood tags are composed.
            genreTags = sourceGenres.flatMap(englishTagsForGenre)
        case .random:
            genreTags = rawGenreTags.enumerated().map { index, genre in
                index.isMultiple(of: 2) ? genre : turkishTag(genre)
            }
        }

        var tags: [String] = []

        if !moodTags.isEmpty {
            for genre in genreTags.prefix(5) {
                for mood in moodTags.prefix(2) {
                    tags.append("\(mood) \(genre)")
                }
            }
        }

        tags.append(contentsOf: genreTags.prefix(8))

        return orderedUnique(tags)
    }

    private func tagsForGenre(_ genre: String) -> [String] {
        let key = genre.lowercased()
        let aliases: [String: [String]] = [
            "lo-fi": ["lo-fi", "chillhop"],
            "hip-hop": ["hip-hop", "rap"],
            "r&b": ["rnb", "rhythm and blues"],
            "k-pop": ["k-pop", "korean pop"],
            "electronic": ["electronic", "electronica"],
            "classical": ["classical"],
            "afrobeat": ["afrobeat", "afropop"],
            "turkish folk": ["turkish folk", "türk halk müziği"],
            "turkish classical": ["turkish classical", "türk sanat müziği"],
            "arabesque": ["arabesque", "arabesk"],
            "anatolian rock": ["anatolian rock", "anadolu rock"]
        ]
        return aliases[key] ?? [key]
    }

    private func englishTagsForGenre(_ genre: String) -> [String] {
        switch genre.lowercased() {
        case "turkish folk": return ["folk", "world"]
        case "turkish classical": return ["classical", "world"]
        case "arabesque": return ["middle eastern", "world"]
        case "anatolian rock": return ["psychedelic rock", "folk rock"]
        default: return tagsForGenre(genre)
        }
    }

    private func tagsForMood(_ moodKey: String) -> [String] {
        switch moodKey {
        case "mood_energetic": return ["energetic", "upbeat"]
        case "mood_calm": return ["chill", "relaxing"]
        case "mood_focused": return ["focus", "instrumental"]
        case "mood_happy": return ["happy", "feel good"]
        case "mood_sad": return ["melancholic", "sad"]
        case "mood_romantic": return ["romantic", "love"]
        case "mood_motivated": return ["motivational", "workout"]
        case "mood_nostalgic": return ["nostalgic", "retro"]
        default: return []
        }
    }

    private func turkishTag(_ tag: String) -> String {
        let lowered = tag.lowercased()
        if lowered.contains("turkish") || lowered.contains("türk")
            || lowered == "arabesk" || lowered == "arabesque"
            || lowered.contains("anatolian") || lowered.contains("anadolu") {
            return tag
        }
        return "turkish \(tag)"
    }

    private func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter {
            let normalized = $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return !normalized.isEmpty && seen.insert(normalized).inserted
        }
    }

    private func pickCandidate(from candidates: [Candidate], excluding: [SongSuggestion]) -> Candidate? {
        let recentArtists = Set(excluding.prefix(8).map { normalizedArtist($0.artist) })
        let freshArtists = candidates.filter { !recentArtists.contains(normalizedArtist($0.artist)) }
        let pool = freshArtists.isEmpty ? candidates : freshArtists
        return Array(pool.prefix(35)).randomElement()
    }

    private func selectDiverseCandidates(
        from candidates: [Candidate],
        excluding: [SongSuggestion],
        count: Int
    ) -> [Candidate] {
        let recentArtists = Set(excluding.prefix(8).map { normalizedArtist($0.artist) })
        let preferred = candidates.filter { !recentArtists.contains(normalizedArtist($0.artist)) }
        let pool = (preferred.count >= count ? preferred : candidates).shuffled()
        var selected: [Candidate] = []
        var artists = Set<String>()
        var tags = Set<String>()

        for candidate in pool where artists.insert(normalizedArtist(candidate.artist)).inserted {
            if tags.insert(candidate.sourceTag).inserted || selected.count >= count / 2 {
                selected.append(candidate)
            }
            if selected.count == count { return selected }
        }

        let selectedKeys = Set(selected.map { $0.song.stableKey })
        for candidate in pool where !selectedKeys.contains(candidate.song.stableKey) {
            selected.append(candidate)
            if selected.count == count { break }
        }
        return selected
    }

    private func makeSuggestion(
        from candidate: Candidate,
        context: RecommendationContext,
        interfaceLanguage: String
    ) -> SongSuggestion {
        let isEnglish = interfaceLanguage == "en"
        let message: String
        switch context {
        case .daily:
            message = isEnglish
                ? "Selected from your favorite genres via Last.fm."
                : "Sevdiğin türlerden Last.fm ile seçildi."
        case .mix:
            message = isEnglish
                ? "A fresh Daily Mix pick based on your genres."
                : "Türlerine göre Daily Mix için seçildi."
        case .discover(let mood):
            message = isEnglish
                ? "Picked for your \(mood.lowercased()) mood and favorite genres."
                : "\(mood) ruh halin ve sevdiğin türler için seçildi."
        }

        return SongSuggestion(title: candidate.title, artist: candidate.artist, message: message)
    }

    private func normalizedArtist(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
    }

    private func isUsable(
        title: String,
        artist: String,
        songLanguagePreference: SongLanguagePreference
    ) -> Bool {
        guard title.count >= 2, artist.count >= 2 else { return false }
        let lowered = title.lowercased()
        let blockedTerms = ["podcast", "interview", "commentary", "karaoke", "tribute"]
        guard !blockedTerms.contains(where: lowered.contains) else { return false }

        if songLanguagePreference == .english {
            let combined = "\(title) \(artist)".lowercased()
            let turkishCharacters = CharacterSet(charactersIn: "çğıöşü")
            guard combined.rangeOfCharacter(from: turkishCharacters) == nil else { return false }
        }

        return true
    }
}
