import Foundation

/// Picks songs through an ordered chain of sources, so one unavailable API
/// never leaves the app without a recommendation.
///
/// Last.fm stays first because it returns real, tagged tracks. When it cannot
/// answer (its data API now asks the key's owner for a Pro plan), a music
/// catalogue takes over, and the AI picker is the last resort.
final class RecommendationEngine {
    static let shared = RecommendationEngine()

    private let lastFMPauseKey = "recommendation.lastFMPausedUntil"
    private let lastFMPause: TimeInterval = 6 * 60 * 60

    /// How long a listener should wait at most, whatever the sources do.
    private let pickDeadline: TimeInterval = 30
    private let mixDeadline: TimeInterval = 45

    /// A mix with fewer songs than this is not a mix.
    private let smallestMix = 3

    private init() {}

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[Recommendations] \(message)")
        #endif
    }

    // MARK: - Daily pick

    func dailySuggestion(
        profile: Profile,
        interfaceLanguage: String,
        excluding: [SongSuggestion]
    ) async throws -> SongSuggestion {
        try await within(pickDeadline) {
            if self.isLastFMAvailable {
                do {
                    return try await LastFMService.shared.getDailySuggestion(
                        genres: profile.genres,
                        songLanguagePreference: profile.songLanguage,
                        interfaceLanguage: interfaceLanguage,
                        excluding: excluding
                    )
                } catch {
                    try self.noteLastFMFailure(error)
                }
            }

            let catalogues = self.catalogues(for: MusicPlatform(profileValue: profile.platform))
            for catalogue in catalogues {
                do {
                    let songs = try await catalogue.findSongs(
                        genres: profile.genres,
                        songLanguagePreference: profile.songLanguage,
                        excluding: excluding,
                        count: 1
                    )
                    if let song = songs.first {
                        return self.suggestion(from: song, interfaceLanguage: interfaceLanguage)
                    }
                } catch {
                    try self.continueAfter(error, from: "\(catalogue.name) daily pick")
                }
            }

            return try await GeminiService.shared.getSongSuggestion(
                genres: profile.genres,
                time: Date(),
                responseLanguage: self.responseLanguage(for: interfaceLanguage),
                songLanguagePreference: profile.songLanguage,
                excluding: excluding,
                checkedIn: catalogues
            )
        }
    }

    // MARK: - Daily mix

    /// - Parameter excluding: What the listener has heard lately, most recent
    ///   first; today's pick belongs in it too.
    func dailyMix(
        profile: Profile,
        interfaceLanguage: String,
        excluding: [SongSuggestion],
        count: Int
    ) async throws -> [SongSuggestion] {
        try await within(mixDeadline) {
            if self.isLastFMAvailable {
                do {
                    return try await LastFMService.shared.getDailyMix(
                        genres: profile.genres,
                        songLanguagePreference: profile.songLanguage,
                        interfaceLanguage: interfaceLanguage,
                        excluding: excluding,
                        count: count
                    )
                } catch {
                    try self.noteLastFMFailure(error)
                }
            }

            let catalogues = self.catalogues(for: MusicPlatform(profileValue: profile.platform))
            for catalogue in catalogues {
                do {
                    let songs = try await catalogue.findSongs(
                        genres: profile.genres,
                        songLanguagePreference: profile.songLanguage,
                        excluding: excluding,
                        count: count
                    )
                    if songs.count >= min(count, self.smallestMix) {
                        return songs.map { self.suggestion(from: $0, interfaceLanguage: interfaceLanguage) }
                    }
                    self.debugLog("\(catalogue.name) found only \(songs.count) songs for the mix")
                } catch {
                    try self.continueAfter(error, from: "\(catalogue.name) mix")
                }
            }

            return try await GeminiService.shared.getDailyMix(
                genres: profile.genres,
                responseLanguage: self.responseLanguage(for: interfaceLanguage),
                songLanguagePreference: profile.songLanguage,
                excluding: excluding,
                count: count,
                checkedIn: catalogues
            )
        }
    }

    // MARK: - Mood discovery

    func discoverSuggestion(
        genres: [String],
        mood: Mood,
        interfaceLanguage: String,
        songLanguagePreference: SongLanguagePreference,
        platform: MusicPlatform,
        excluding: [SongSuggestion]
    ) async throws -> SongSuggestion {
        let isEnglish = interfaceLanguage == "en"
        let started = Date()

        return try await within(pickDeadline) {
            if self.isLastFMAvailable {
                do {
                    return try await LastFMService.shared.getDiscoverSuggestion(
                        genres: genres,
                        moodKey: mood.nameKey,
                        moodLabel: mood.name(isEnglish: isEnglish),
                        songLanguagePreference: songLanguagePreference,
                        interfaceLanguage: interfaceLanguage,
                        excluding: excluding
                    )
                } catch {
                    try self.noteLastFMFailure(error)
                }
            }

            let catalogues = self.catalogues(for: platform)
            for catalogue in catalogues {
                let found: [CatalogueSong]
                do {
                    found = try await catalogue.findSongs(
                        genres: genres,
                        songLanguagePreference: songLanguagePreference,
                        excluding: excluding,
                        count: 20,
                        perArtist: catalogue.songsPerArtistToChooseFrom
                    )
                } catch {
                    try self.continueAfter(error, from: "\(catalogue.name) mood search")
                    continue
                }

                let songs = found.map {
                    // Until the AI has matched the mood, the note must not claim it.
                    SongSuggestion(
                        title: $0.title,
                        artist: $0.artist,
                        message: isEnglish
                            ? "Picked for this moment from the genres you love."
                            : "Sevdiğin türler arasından bu an için seçildi."
                    )
                }

                var choice = songs.randomElement()
                do {
                    // Leaves time to fall back on a found song. The first AI
                    // service alone may take 15 seconds before the second is asked.
                    let timeLeft = self.pickDeadline - 2 - Date().timeIntervalSince(started)
                    choice = try await self.within(max(1, min(20, timeLeft))) {
                        try await GeminiService.shared.chooseSong(
                            from: songs,
                            mood: mood.nameEn,
                            responseLanguage: self.responseLanguage(for: interfaceLanguage)
                        )
                    }
                } catch {
                    try self.continueAfter(error, from: "Choosing by mood")
                }

                if let choice {
                    if let index = songs.firstIndex(where: { $0.stableKey == choice.stableKey }) {
                        self.remember(found[index].details, for: choice)
                    }
                    return choice
                }
            }

            return try await GeminiService.shared.getSongSuggestionForMood(
                mood: mood.name(isEnglish: isEnglish),
                genres: genres,
                responseLanguage: self.responseLanguage(for: interfaceLanguage),
                songLanguagePreference: songLanguagePreference,
                excluding: excluding,
                checkedIn: catalogues
            )
        }
    }

    // MARK: - Catalogues

    /// The catalogues to find songs in, best first; each stands in for the
    /// others.
    ///
    /// Spotify wants its songs to lead back to Spotify, so it only comes first
    /// for those who listen there. For everybody else Apple's catalogue does:
    /// it has no limit that all listeners share and brings the cover along.
    private func catalogues(for platform: MusicPlatform) -> [any SongCatalogue] {
        platform == .spotify
            ? [SpotifyService.shared, AppleCatalogue.shared]
            : [AppleCatalogue.shared, SpotifyService.shared]
    }

    /// Keeps what the catalogue knows about a song, so that its cover appears
    /// and the song opens without another search.
    private func remember(_ details: SongDetails, for song: SongSuggestion) {
        if let id = details.spotifyID { SongLinks.shared.remember(id, for: song, in: .spotify) }
        if let release = details.release { ArtworkService.shared.remember(release, for: song) }
    }

    // MARK: - Source availability

    private var isLastFMAvailable: Bool {
        guard let pausedUntil = UserDefaults.standard.object(forKey: lastFMPauseKey) as? Date else {
            return true
        }
        return Date() >= pausedUntil
    }

    /// A missing key or plan will not fix itself within a session, so those
    /// pause Last.fm for a while instead of costing a failed request each time.
    private func noteLastFMFailure(_ error: Error) throws {
        try continueAfter(error, from: "Last.fm")

        guard let lastFMError = error as? LastFMService.LastFMError else { return }
        switch lastFMError {
        case .missingAPIKey, .subscriptionRequired:
            UserDefaults.standard.set(Date().addingTimeInterval(lastFMPause), forKey: lastFMPauseKey)
        case .badResponse, .noCandidates, .rateLimited:
            break
        }
    }

    /// Lets the next source try, unless it would fail for the same reason.
    private func continueAfter(_ error: Error, from source: String) throws {
        debugLog("\(source) failed (\(error.localizedDescription))")
        if error.stopsEverySource { throw error }
    }

    /// Runs the work, but gives up after `seconds`.
    private func within<Value: Sendable>(
        _ seconds: TimeInterval,
        _ work: @escaping () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }

            guard let value = try await group.next() else { throw CancellationError() }
            return value
        }
    }

    private func responseLanguage(for interfaceLanguage: String) -> String {
        interfaceLanguage == "en" ? "English" : "Turkish"
    }

    // MARK: - Messages

    /// The song with a note that says, truthfully, why it is here.
    private func suggestion(
        from song: CatalogueSong,
        interfaceLanguage: String
    ) -> SongSuggestion {
        let genre = LanguageManager.shared.localized(song.genre)
        let note: String
        if interfaceLanguage == "en" {
            note = song.isNeighbour
                ? "Close to your taste in \(genre)."
                : "Picked because you like \(genre)."
        } else {
            note = song.isNeighbour
                ? "\(genre) zevkine yakın bir seçim."
                : "\(genre) sevdiğin için seçildi."
        }
        let suggestion = SongSuggestion(title: song.title, artist: song.artist, message: note)
        remember(song.details, for: suggestion)
        return suggestion
    }

    enum Request {
        case song, mix
    }

    /// What to tell the listener when every source failed. Technical details
    /// stay in the debug log; the screen says what happened and what to do.
    static func userMessage(for error: Error, request: Request = .song, isEnglish: Bool) -> String {
        if let code = (error as? URLError)?.code {
            if code.meansNoConnection {
                return isEnglish
                    ? "You seem to be offline. Check your connection and try again."
                    : "Çevrimdışı görünüyorsun. Bağlantını kontrol edip tekrar dene."
            }
            if code == .timedOut {
                return isEnglish
                    ? "That took too long. Please try again."
                    : "Bu biraz uzun sürdü. Lütfen tekrar dene."
            }
        }

        switch request {
        case .song:
            return isEnglish
                ? "We couldn't find a new song right now. Please try again in a moment."
                : "Şu an yeni bir şarkı bulamadık. Birazdan tekrar dener misin?"
        case .mix:
            return isEnglish
                ? "We couldn't build your mix right now. Please try again in a moment."
                : "Mix'ini şu an hazırlayamadık. Birazdan tekrar dener misin?"
        }
    }
}

// MARK: - Errors

private extension URLError.Code {
    var meansNoConnection: Bool {
        switch self {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .internationalRoamingOff, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return true
        default:
            return false
        }
    }
}

extension Error {
    /// True when no other source could answer either: the device is offline,
    /// or nobody is waiting for the answer any more.
    var stopsEverySource: Bool {
        if self is CancellationError { return true }
        switch (self as? URLError)?.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .cancelled: return true
        default: return false
        }
    }
}
