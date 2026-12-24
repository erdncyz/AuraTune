import Foundation
import SwiftUI
import Combine

@MainActor
class SettingsViewModel: ObservableObject {
    @Published var wakeUpTime: Date = Date()
    @Published var selectedGenres: Set<String> = []
    @Published var userName: String = ""
    @Published var selectedPlatform: String = "Spotify"
    @Published var selectedSongLanguage: SongLanguagePreference = .random
    @Published var isSaving = false
    @Published var hasChanges = false

    private var originalName: String = ""
    private var originalTime: Date = Date()
    private var originalGenres: Set<String> = []
    private var originalPlatform: String = "Spotify"
    private var originalSongLanguage: SongLanguagePreference = .random
    
    let availableGenres = [
        "Pop", "Rock", "Lo-Fi", "Jazz", "Classical", "Hip-Hop", "Electronic", "Indie",
        "R&B", "Country", "Metal", "K-Pop", "Reggae", "Blues", "Soul", "Funk",
        "Punk", "Folk", "Disco", "Techno", "House", "Trance", "Dubstep",
        "Ambient", "Acoustic", "Latin", "Afrobeat",
        "Turkish Folk", "Turkish Classical", "Arabesque", "Anatolian Rock"
    ]
    let availablePlatforms = ["Spotify", "Apple Music", "YouTube Music"]
    
    func loadProfile(_ profile: Profile) {
        self.userName = profile.name
        self.wakeUpTime = profile.wakeUpTime
        self.selectedGenres = Set(profile.genres)
        self.selectedPlatform = profile.platform
        self.selectedSongLanguage = profile.songLanguage
        // Store originals
        self.originalName = profile.name
        self.originalTime = profile.wakeUpTime
        self.originalGenres = Set(profile.genres)
        self.originalPlatform = profile.platform
        self.originalSongLanguage = profile.songLanguage
        self.hasChanges = false
    }

    func checkChanges() {
        hasChanges = userName != originalName
            || selectedPlatform != originalPlatform
            || selectedSongLanguage != originalSongLanguage
            || selectedGenres != originalGenres
            || !Calendar.current.isDate(wakeUpTime, equalTo: originalTime, toGranularity: .minute)
    }
    
    func toggleGenre(_ genre: String) {
        if selectedGenres.contains(genre) {
            selectedGenres.remove(genre)
        } else {
            if selectedGenres.count < Profile.maxGenreSelection {
                selectedGenres.insert(genre)
            }
        }
    }
    
    func saveSettings() async throws {
        isSaving = true
        defer { isSaving = false }

        let updatedProfile = Profile(
            name: userName,
            wakeUpTime: wakeUpTime,
            genres: Array(selectedGenres),
            platform: selectedPlatform,
            songLanguage: selectedSongLanguage
        )

        try await FirebaseManager.shared.saveProfile(updatedProfile)

        // What was sent, not what the fields hold by now.
        originalName = updatedProfile.name
        originalTime = updatedProfile.wakeUpTime
        originalGenres = Set(updatedProfile.genres)
        originalPlatform = updatedProfile.platform
        originalSongLanguage = updatedProfile.songLanguage
        checkChanges()
    }
}
