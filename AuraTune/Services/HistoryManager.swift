import Foundation
import SwiftUI
import Combine
import FirebaseAuth

struct HistoryEntry: Codable, Identifiable {
    let id: UUID
    let song: SongSuggestion
    let timestamp: Date
    let source: String // "daily", "discover", "mix"

    enum CodingKeys: String, CodingKey {
        case id
        case song
        case timestamp
        case source
    }
}

@MainActor
final class HistoryManager: ObservableObject {
    static let shared = HistoryManager()

    @Published private(set) var history: [HistoryEntry] = []

    private let sharedKey = "songHistory"
    private var account: String?
    private var accountChanges: AnyCancellable?
    /// Every account has its own list on this device.
    private var storageKey: String { account.map { "\(sharedKey).\($0)" } ?? sharedKey }
    private let maxHistoryEntries = 100

    private init() {
        accountChanges = FirebaseManager.shared.$currentUser
            .map { $0?.uid }
            .removeDuplicates()
            .sink { [weak self] account in self?.open(account) }
    }

    private func open(_ account: String?) {
        self.account = account
        let defaults = UserDefaults.standard
        // Songs saved before the lists were separate go to the first account that signs in.
        if account != nil, let songs = defaults.data(forKey: sharedKey) {
            if defaults.data(forKey: storageKey) == nil {
                defaults.set(songs, forKey: storageKey)
            }
            defaults.removeObject(forKey: sharedKey)
        }
        loadHistory()
    }

    func addEntry(_ song: SongSuggestion, source: String = "daily") {
        let entry = HistoryEntry(id: UUID(), song: song, timestamp: Date(), source: source)
        history.insert(entry, at: 0)

        // Keep only last 100 entries
        if history.count > maxHistoryEntries {
            history = Array(history.prefix(maxHistoryEntries))
        }

        persistHistory()
    }

    func removeEntry(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        persistHistory()
    }

    func clearHistory() {
        history = []
        persistHistory()
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data)
        else {
            history = []
            return
        }
        history = decoded
    }

    private func persistHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
