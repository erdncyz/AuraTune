import Foundation

/// Remembers where songs open, so a second tap needs no search.
final class SongLinks {
    static let shared = SongLinks()

    enum Service: String {
        case spotify, youTube
    }

    private struct Link: Codable {
        /// Nil when the service was searched and does not have the song.
        let id: String?
        let foundAt: Date
    }

    /// What is known about a song in one service.
    enum Knowledge: Equatable {
        case known(String)
        case missing
        case unknown
    }

    /// YouTube's terms let an app keep search results for 30 days at most.
    private static let lifetime: TimeInterval = 30 * 24 * 60 * 60
    /// A song that is missing today may be there next week.
    private static let lifetimeOfMissing: TimeInterval = 3 * 24 * 60 * 60
    private let maximumLinks = 800

    private var links: [String: Link] = [:]
    private var saveTask: Task<Void, Never>?
    private let fileURL: URL

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = caches.appendingPathComponent("song-links.json")

        if let data = try? Data(contentsOf: fileURL),
           let stored = try? JSONDecoder().decode([String: Link].self, from: data) {
            links = stored
            if dropExpired() { scheduleSave() }
        }
    }

    func link(for song: SongSuggestion, in service: Service) -> Knowledge {
        guard let link = links[key(song, service)], !Self.isExpired(link) else { return .unknown }
        return link.id.map(Knowledge.known) ?? .missing
    }

    /// - Parameter id: Nil when the service does not have the song.
    func remember(_ id: String?, for song: SongSuggestion, in service: Service) {
        links[key(song, service)] = Link(id: id, foundAt: Date())
        _ = dropExpired()

        if links.count > maximumLinks {
            let oldest = links.sorted { $0.value.foundAt < $1.value.foundAt }.prefix(links.count - maximumLinks)
            for entry in oldest { links[entry.key] = nil }
        }
        scheduleSave()
    }

    private func key(_ song: SongSuggestion, _ service: Service) -> String {
        "\(service.rawValue)|\(song.stableKey)"
    }

    private static func isExpired(_ link: Link) -> Bool {
        let age = Date().timeIntervalSince(link.foundAt)
        // A date in the future means the clock was changed.
        return age < 0 || age > (link.id == nil ? lifetimeOfMissing : lifetime)
    }

    private func dropExpired() -> Bool {
        let count = links.count
        links = links.filter { !Self.isExpired($0.value) }
        return links.count != count
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            // Opening a song takes the listener out of the app, so this is
            // written soon.
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled, let self,
                  let data = try? JSONEncoder().encode(self.links) else { return }
            try? data.write(to: self.fileURL, options: .atomic)
        }
    }
}
