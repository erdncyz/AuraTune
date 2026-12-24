import Foundation

/// A place where a song opens.
struct SongDestination: Equatable {
    let url: URL
    /// Worth opening only when an installed app takes the link.
    var needsApp = false
}

/// Knows where a song opens in each streaming service: the song itself if it
/// can be found in time, otherwise a search for it.
final class MusicPlaybackResolver {
    static let shared = MusicPlaybackResolver()

    /// How long somebody who wants to hear a song waits at most.
    private let patience: TimeInterval = 4

    private init() {}

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[Playback] \(message)")
        #endif
    }

    /// The places to try, best first. The last one opens on every device.
    func destinations(for song: SongSuggestion, on platform: MusicPlatform) async -> [SongDestination] {
        let query = Self.encoded("\(SongMatch.searchTitle(song.title)) \(song.artist)")

        let addresses: [(address: String, needsApp: Bool)]
        switch platform {
        case .spotify:
            let id = await result(within: patience) { await self.spotifyID(for: song) }
            addresses = [(id.map { "https://open.spotify.com/track/\($0)" }
                ?? "https://open.spotify.com/search/\(query)", false)]

        case .appleMusic:
            let page = await result(within: patience) { await self.applePage(for: song) }
            let country = Locale.current.region?.identifier.lowercased() ?? "us"
            addresses = [(page ?? "https://music.apple.com/\(country)/search?term=\(query)", false)]

        case .youtubeMusic:
            // Who does not have YouTube Music usually has YouTube, which plays
            // the same video. Without either, YouTube Music works in the browser.
            let id = await result(within: patience) { await self.youTubeID(for: song) }
            let music = "https://music.youtube.com/" + (id.map { "watch?v=\($0)" } ?? "search?q=\(query)")
            let video = "https://www.youtube.com/" + (id.map { "watch?v=\($0)" } ?? "results?search_query=\(query)")
            addresses = [(music, true), (video, true), (music, false)]
        }

        debugLog("\(platform.name): \(addresses.last?.address ?? "-")")
        return addresses.compactMap { entry in
            URL(string: entry.address).map { SongDestination(url: $0, needsApp: entry.needsApp) }
        }
    }

    // MARK: - The song itself

    private func spotifyID(for song: SongSuggestion) async -> String? {
        await rememberedID(for: song, in: .spotify) {
            try await SpotifyService.shared.trackID(title: song.title, artist: song.artist)
        }
    }

    private func youTubeID(for song: SongSuggestion) async -> String? {
        await rememberedID(for: song, in: .youTube) {
            try await YouTubeService.shared.videoID(title: song.title, artist: song.artist)
        }
    }

    /// Asks Apple directly instead of waiting behind the covers, which leave
    /// some of the requests for this.
    private func applePage(for song: SongSuggestion) async -> String? {
        if let known = ArtworkService.shared.cachedMetadata(for: song) { return known.page }

        let catalogue = AppleCatalogue.shared
        for storefront in catalogue.storefronts(for: "\(song.title) \(song.artist)") {
            guard catalogue.waitingTime() <= 0 else { return nil }
            do {
                if let match = try await catalogue.song(
                    title: song.title,
                    artist: song.artist,
                    storefront: storefront
                ) {
                    ArtworkService.shared.remember(match.release, for: song)
                    return match.trackViewUrl
                }
            } catch {
                debugLog("Apple could not be searched: \(error.localizedDescription)")
                return nil
            }
        }
        return nil
    }

    /// Asks the service only for songs it has not been asked for lately.
    private func rememberedID(
        for song: SongSuggestion,
        in service: SongLinks.Service,
        search: () async throws -> String?
    ) async -> String? {
        switch SongLinks.shared.link(for: song, in: service) {
        case .known(let id): return id
        case .missing: return nil
        case .unknown: break
        }

        do {
            let id = try await search()
            SongLinks.shared.remember(id, for: song, in: service)
            return id
        } catch {
            debugLog("\(service.rawValue) could not be searched: \(error.localizedDescription)")
            return nil
        }
    }

    private static func encoded(_ value: String) -> String {
        // Allowed in a query as a whole, but these would cut one value short:
        // "Rock & Roll" was searched for as "Rock".
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?/;")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
