import Foundation
import SwiftUI
import Combine
import FirebaseAuth

@MainActor
final class FavoritesManager: ObservableObject {
    static let shared = FavoritesManager()

    @Published private(set) var favorites: [SongSuggestion] = []

    private let sharedKey = "favoriteSongs"
    private var account: String?
    private var accountChanges: AnyCancellable?
    /// Every account has its own list on this device.
    private var storageKey: String { account.map { "\(sharedKey).\($0)" } ?? sharedKey }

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
        loadFavorites()
    }

    func toggleFavorite(_ song: SongSuggestion) {
        if let index = favorites.firstIndex(where: { $0.stableKey == song.stableKey }) {
            favorites.remove(at: index)
        } else {
            favorites.insert(song, at: 0)
        }
        persistFavorites()
    }

    func isFavorite(_ song: SongSuggestion) -> Bool {
        favorites.contains(where: { $0.stableKey == song.stableKey })
    }

    func removeFavorite(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        persistFavorites()
    }

    private func loadFavorites() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SongSuggestion].self, from: data)
        else {
            favorites = []
            return
        }
        favorites = decoded
    }

    private func persistFavorites() {
        guard let data = try? JSONEncoder().encode(favorites) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
