import SwiftUI
import UIKit

/// Finds album artwork for a recommended song and keeps it close.
///
/// Songs only carry a title and an artist, so the release is looked up once in
/// Apple's catalogue, then remembered on disk. When nothing matches, views fall
/// back to a generated cover, so a missing result is never visible as a gap.
final class ArtworkService {
    static let shared = ArtworkService()

    #if DEBUG
    /// `-AuraStoreShots YES`: store screenshots must not show record sleeves.
    private static let drawsPlainCovers = UserDefaults.standard.bool(forKey: "AuraStoreShots")
    #endif

    enum Quality: String {
        case thumbnail
        case large

        /// Sharp on a 3x screen: shelves draw covers at about 148 pt and the
        /// song sheet at up to 330 pt.
        var pixels: Int { self == .thumbnail ? 450 : 1000 }
    }

    private enum LookupOutcome {
        case resolved(SongRelease)
        /// Not an answer: the request failed, so the song should be asked again.
        case failed(pause: TimeInterval)
    }

    private struct PendingLookup {
        let song: SongSuggestion
        /// Songs asked for later go first, so what is on screen now is not
        /// stuck behind what was scrolled past. 0 is for preparing ahead.
        var burst: Int
        /// Inside one burst, top to bottom.
        var order: Int
        var failures = 0
    }

    // Lookups run one at a time and inside the catalogue's limit; when it
    // pushes back they wait, they are not dropped.
    private let minimumSpacing: TimeInterval = 0.3
    private let maximumFailures = 3

    private let negativeResultLifetime: TimeInterval = 3 * 24 * 60 * 60
    private let maximumEntries = 600

    private var metadata: [String: SongRelease] = [:]
    private var pending: [String: PendingLookup] = [:]
    private var waiters: [String: [CheckedContinuation<SongRelease?, Never>]] = [:]
    private var worker: Task<Void, Never>?

    // Measured with a clock that a changed system time does not move. The
    // system uptime would need a reason in the app's privacy manifest.
    private let start = ContinuousClock.now
    private var latestRequest: TimeInterval = -1
    private var pausedUntil: TimeInterval = 0
    private var burstStartedAt: TimeInterval = -1
    private var currentBurst = 0
    private var nextOrder = 0

    private let images = NSCache<NSString, UIImage>()
    private var downloads: [String: Task<UIImage?, Never>] = [:]
    private var palettes: [String: AuraPalette] = [:]
    private var saveTask: Task<Void, Never>?

    private let session: URLSession
    private let metadataURL: URL

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        metadataURL = caches.appendingPathComponent("song-releases.json")

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 12
        // Offline, a lookup waits for the connection instead of failing, so
        // covers fill in by themselves once it is back.
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForResource = 10 * 60
        configuration.urlCache = URLCache(
            memoryCapacity: 16 << 20,
            diskCapacity: 256 << 20,
            directory: caches.appendingPathComponent("ArtworkImages", isDirectory: true)
        )
        session = URLSession(configuration: configuration)

        images.countLimit = 160
        images.totalCostLimit = 96 << 20

        if let data = try? Data(contentsOf: metadataURL),
           let stored = try? JSONDecoder().decode([String: SongRelease].self, from: data) {
            metadata = stored
        }
    }

    // MARK: - Metadata

    /// What is already known about a song, without touching the network.
    func cachedMetadata(for song: SongSuggestion) -> SongRelease? {
        #if DEBUG
        if Self.drawsPlainCovers { return nil }
        #endif
        return metadata[song.stableKey]
    }

    /// Takes over what a search for songs has already brought along, which
    /// saves the lookup.
    func remember(_ release: SongRelease, for song: SongSuggestion) {
        store(release, for: song.stableKey)
        finish(song.stableKey, with: release)
    }

    /// - Parameter isOnScreen: `false` while a song is only being prepared; it
    ///   then waits behind the songs someone is looking at.
    func metadata(for song: SongSuggestion, isOnScreen: Bool = true) async -> SongRelease? {
        #if DEBUG
        if Self.drawsPlainCovers { return nil }
        #endif
        let key = song.stableKey
        if let known = metadata[key], !isStale(known) { return known }

        enqueue(song, isOnScreen: isOnScreen)
        return await withCheckedContinuation { continuation in
            waiters[key, default: []].append(continuation)
        }
    }

    /// Warms the cover and colours of songs that are about to be shown.
    func prefetch(_ songs: [SongSuggestion]) {
        Task { [weak self] in
            for song in songs {
                _ = await self?.palette(for: song, isOnScreen: false)
            }
        }
    }

    /// Gets one song's cover and colours ready, but gives up waiting after
    /// `seconds` so a slow lookup never holds a result back.
    func warmUp(_ song: SongSuggestion, upTo seconds: TimeInterval) async {
        _ = await result(within: seconds) { await self.palette(for: song) }
    }

    private func isStale(_ info: SongRelease) -> Bool {
        info.artwork == nil && Date().timeIntervalSince(info.resolvedAt) > negativeResultLifetime
    }

    // MARK: - Lookup queue

    /// Seconds since this service started.
    private var elapsed: TimeInterval {
        let parts = start.duration(to: .now).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    private func enqueue(_ song: SongSuggestion, isOnScreen: Bool) {
        let burst = isOnScreen ? burstForNow() : 0
        nextOrder += 1

        if var known = pending[song.stableKey] {
            guard burst > known.burst else { return }
            known.burst = burst
            known.order = nextOrder
            pending[song.stableKey] = known
        } else {
            pending[song.stableKey] = PendingLookup(song: song, burst: burst, order: nextOrder)
        }

        if worker == nil {
            worker = Task { [weak self] in await self?.workThroughPending() }
        }
    }

    /// Requests made within a quarter of a second belong together: they are
    /// the rows of one screen.
    private func burstForNow() -> Int {
        let now = elapsed
        if burstStartedAt < 0 || now - burstStartedAt > 0.25 {
            currentBurst += 1
            burstStartedAt = now
        }
        return currentBurst
    }

    private func workThroughPending() async {
        while !pending.isEmpty {
            // Wait first, choose after: something more urgent may have come in.
            await waitForTurn()
            guard let (key, lookup) = mostUrgent() else { break }

            switch await lookUp(lookup.song) {
            case .resolved(let info):
                store(info, for: key)
                finish(key, with: info)

            case .failed(let pause):
                pausedUntil = elapsed + pause
                if lookup.failures + 1 >= maximumFailures {
                    finish(key, with: nil)
                } else {
                    pending[key]?.failures += 1
                }
            }
        }
        worker = nil
    }

    private func mostUrgent() -> (key: String, value: PendingLookup)? {
        pending.min { lhs, rhs in
            lhs.value.burst == rhs.value.burst
                ? lhs.value.order < rhs.value.order
                : lhs.value.burst > rhs.value.burst
        }
    }

    private func finish(_ key: String, with info: SongRelease?) {
        pending[key] = nil
        for waiter in waiters.removeValue(forKey: key) ?? [] {
            waiter.resume(returning: info)
        }
    }

    private func waitForTurn() async {
        while true {
            let now = elapsed
            let wait = max(
                pausedUntil - now,
                latestRequest + minimumSpacing - now,
                AppleCatalogue.shared.waitingTime(isForCover: true)
            )
            guard wait > 0 else { return }
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        }
    }

    private func lookUp(_ song: SongSuggestion) async -> LookupOutcome {
        let catalogue = AppleCatalogue.shared

        for storefront in catalogue.storefronts(for: "\(song.title) \(song.artist)") {
            await waitForTurn()
            latestRequest = elapsed
            do {
                let match = try await catalogue.song(
                    title: song.title,
                    artist: song.artist,
                    storefront: storefront,
                    using: session
                )
                if let match { return .resolved(match.release) }
            } catch CatalogueError.rateLimited {
                // The catalogue itself knows how long to wait.
                return .failed(pause: 0)
            } catch CatalogueError.badResponse {
                return .failed(pause: 5)
            } catch {
                return .failed(pause: 3)
            }
        }
        return .resolved(SongRelease(resolvedAt: Date()))
    }

    private func store(_ info: SongRelease, for key: String) {
        metadata[key] = info

        if metadata.count > maximumEntries {
            let overflow = metadata.count - maximumEntries
            let oldest = metadata.sorted { $0.value.resolvedAt < $1.value.resolvedAt }.prefix(overflow)
            for entry in oldest { metadata[entry.key] = nil }
        }
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled, let self else { return }
            self.persist()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(metadata) else { return }
        try? data.write(to: metadataURL, options: .atomic)
    }

    // MARK: - Images

    /// An already decoded image, if one is in memory. Falls back to the other
    /// size so a thumbnail can stand in while the large cover loads.
    func cachedImage(for song: SongSuggestion, quality: Quality) -> UIImage? {
        images.object(forKey: cacheKey(song, .large))
            ?? images.object(forKey: cacheKey(song, .thumbnail))
    }

    func image(
        for song: SongSuggestion,
        quality: Quality,
        isOnScreen: Bool = true
    ) async -> UIImage? {
        // The large cover serves every size; a small one is never fetched to
        // take its place.
        if let large = images.object(forKey: cacheKey(song, .large)) { return large }

        let key = cacheKey(song, quality)
        if let cached = images.object(forKey: key) { return cached }
        if let running = downloads[key as String] {
            if isOnScreen, pending[song.stableKey] != nil { enqueue(song, isOnScreen: true) }
            return await running.value
        }

        let task = Task<UIImage?, Never> { [weak self] in
            await self?.download(song, quality: quality, isOnScreen: isOnScreen)
        }
        downloads[key as String] = task

        let result = await task.value
        downloads[key as String] = nil
        return result
    }

    private func download(
        _ song: SongSuggestion,
        quality: Quality,
        isOnScreen: Bool
    ) async -> UIImage? {
        guard let info = await metadata(for: song, isOnScreen: isOnScreen),
              let url = Self.artworkURL(from: info, quality: quality),
              let (data, response) = try? await session.data(from: url) else { return nil }

        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        if status == 404 || status == 410 {
            // The cover has moved: forget it, so the song is looked up again.
            metadata[song.stableKey] = nil
            scheduleSave()
        }
        guard status == 200, let decoded = UIImage(data: data) else { return nil }

        let prepared = await decoded.byPreparingForDisplay() ?? decoded
        let cost = Int(prepared.size.width * prepared.scale * prepared.size.height * prepared.scale * 4)
        images.setObject(prepared, forKey: cacheKey(song, quality), cost: cost)
        return prepared
    }

    private func cacheKey(_ song: SongSuggestion, _ quality: Quality) -> NSString {
        "\(song.stableKey)#\(quality.rawValue)" as NSString
    }

    private static func artworkURL(from info: SongRelease, quality: Quality) -> URL? {
        guard let artwork = info.artwork else { return nil }
        let sized = artwork.replacingOccurrences(
            of: "100x100bb",
            with: "\(quality.pixels)x\(quality.pixels)bb"
        )
        return URL(string: sized)
    }

    // MARK: - Palette

    func cachedPalette(for song: SongSuggestion) -> AuraPalette? {
        palettes[song.stableKey]
    }

    /// The song's aura: colours from its cover, or its seeded palette.
    func palette(for song: SongSuggestion, isOnScreen: Bool = true) async -> AuraPalette {
        let key = song.stableKey
        if let cached = palettes[key] { return cached }

        guard let image = await image(for: song, quality: .thumbnail, isOnScreen: isOnScreen),
              let derived = AuraPalette.fromArtwork(Self.dominantColors(in: image)) else {
            return .seeded(key)
        }
        palettes[key] = derived
        return derived
    }

    private static func dominantColors(in image: UIImage) -> [UIColor] {
        guard let cgImage = image.cgImage else { return [] }

        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }

        struct Sample {
            let red: Double
            let green: Double
            let blue: Double
            let score: Double

            func distance(to other: Sample) -> Double {
                let r = red - other.red, g = green - other.green, b = blue - other.blue
                return (r * r + g * g + b * b).squareRoot()
            }
        }

        var samples: [Sample] = []
        samples.reserveCapacity(side * side)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[index]) / 255
            let green = Double(pixels[index + 1]) / 255
            let blue = Double(pixels[index + 2]) / 255
            let brightest = max(red, green, blue)
            let darkest = min(red, green, blue)
            let saturation = brightest == 0 ? 0 : (brightest - darkest) / brightest
            // Colourful mid-tones describe a cover better than its blacks and whites.
            let score = saturation * (1 - abs(brightest - 0.62)) + 0.05
            samples.append(Sample(red: red, green: green, blue: blue, score: score))
        }

        guard let first = samples.max(by: { $0.score < $1.score }) else { return [] }
        var chosen = [first]
        while chosen.count < 3 {
            let next = samples.max { lhs, rhs in
                let lhsSpread = (chosen.map { lhs.distance(to: $0) }.min() ?? 0) * (0.35 + lhs.score)
                let rhsSpread = (chosen.map { rhs.distance(to: $0) }.min() ?? 0) * (0.35 + rhs.score)
                return lhsSpread < rhsSpread
            }
            guard let next else { break }
            chosen.append(next)
        }

        return chosen.map { UIColor(red: $0.red, green: $0.green, blue: $0.blue, alpha: 1) }
    }
}
