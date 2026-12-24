import Foundation
import SwiftUI
import Combine
import FirebaseAuth

struct Mood: Identifiable, Equatable {
    let nameKey: String   // localization key
    let nameTr: String
    let nameEn: String

    var id: String { nameKey }
}

extension Mood {
    static let all: [Mood] = [
        Mood(nameKey: "mood_energetic", nameTr: "Enerjik", nameEn: "Energetic"),
        Mood(nameKey: "mood_calm", nameTr: "Sakin", nameEn: "Calm"),
        Mood(nameKey: "mood_focused", nameTr: "Odaklı", nameEn: "Focused"),
        Mood(nameKey: "mood_happy", nameTr: "Mutlu", nameEn: "Happy"),
        Mood(nameKey: "mood_sad", nameTr: "Hüzünlü", nameEn: "Melancholic"),
        Mood(nameKey: "mood_romantic", nameTr: "Romantik", nameEn: "Romantic"),
        Mood(nameKey: "mood_motivated", nameTr: "Motive", nameEn: "Motivated"),
        Mood(nameKey: "mood_nostalgic", nameTr: "Nostaljik", nameEn: "Nostalgic")
    ]
}

extension Mood {
    static func named(_ key: String) -> Mood? {
        all.first { $0.nameKey == key }
    }

    func name(isEnglish: Bool) -> String {
        isEnglish ? nameEn : nameTr
    }

    /// The SF Symbol that stands for the mood.
    var symbol: String {
        switch nameKey {
        case "mood_energetic": return "bolt.fill"
        case "mood_calm": return "leaf.fill"
        case "mood_focused": return "scope"
        case "mood_happy": return "sun.max.fill"
        case "mood_sad": return "cloud.rain.fill"
        case "mood_romantic": return "heart.fill"
        case "mood_motivated": return "figure.run"
        case "mood_nostalgic": return "recordingtape"
        default: return "music.note"
        }
    }

    /// The aura the mood is painted with.
    var palette: AuraPalette {
        switch nameKey {
        case "mood_energetic": return .ember
        case "mood_calm": return .ocean
        case "mood_focused": return .slate
        case "mood_happy": return .golden
        case "mood_sad": return .midnight
        case "mood_romantic": return .rose
        case "mood_motivated": return .forest
        case "mood_nostalgic": return .copper
        default: return .sunrise
        }
    }

    /// A short line that says what the mood sounds like.
    func tagline(isEnglish: Bool) -> String {
        switch nameKey {
        case "mood_energetic": return isEnglish ? "Turn the tempo up" : "Tempoyu yükselt"
        case "mood_calm": return isEnglish ? "Take a slow breath" : "Derin bir nefes al"
        case "mood_focused": return isEnglish ? "Tune the world out" : "Dünyayı sustur"
        case "mood_happy": return isEnglish ? "Sunshine on repeat" : "Güneş gibi parla"
        case "mood_sad": return isEnglish ? "Sit with the feeling" : "Duygunla kal"
        case "mood_romantic": return isEnglish ? "Follow your heart" : "Kalbini dinle"
        case "mood_motivated": return isEnglish ? "Chase the goal" : "Hedefe kilitlen"
        case "mood_nostalgic": return isEnglish ? "Back to the good days" : "Eski güzel günler"
        default: return ""
        }
    }
}

@MainActor
class DiscoverViewModel: ObservableObject {
    @Published var selectedMood: Mood? = nil
    @Published private(set) var suggestion: SongSuggestion? = nil
    /// The mood `suggestion` was found for; it stays put if the selection changes.
    @Published private(set) var suggestionMood: Mood? = nil
    @Published private(set) var isLoading = false
    @Published private var searchError: Error? = nil

    /// Worded when it is shown, so it follows the app language.
    var errorMessage: String? {
        searchError.map {
            RecommendationEngine.userMessage(
                for: $0,
                isEnglish: LanguageManager.shared.currentLanguage == "en"
            )
        }
    }

    /// Counts the searches, so the answer of one that a newer search has
    /// overtaken is dropped.
    private var latestSearch = 0

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[DiscoverFlow] \(message)")
        #endif
    }

    func clearResult() {
        suggestion = nil
        searchError = nil
    }

    /// Looks for a song for `mood`. A search that is still running gives way:
    /// cancel its task before starting a new one.
    func fetchSuggestion(
        for mood: Mood,
        genres: [String],
        interfaceLanguage: String,
        songLanguagePreference: SongLanguagePreference,
        platform: MusicPlatform
    ) async {
        latestSearch += 1
        let search = latestSearch
        let account = FirebaseManager.shared.currentUser?.uid
        isLoading = true
        clearResult()

        debugLog("Starting discover suggestion. mood=\(mood.nameEn), langPref=\(songLanguagePreference.rawValue), genres=\(genres.count)")

        do {
            let result = try await RecommendationEngine.shared.discoverSuggestion(
                genres: genres,
                mood: mood,
                interfaceLanguage: interfaceLanguage,
                songLanguagePreference: songLanguagePreference,
                platform: platform,
                excluding: HistoryManager.shared.history.map(\.song)
            )
            guard search == latestSearch, !Task.isCancelled else { return }
            debugLog("Discover suggestion selected: \(result.stableKey)")

            // A short wait for the cover lets the song arrive with its own
            // colours instead of changing them a moment after it appears.
            await ArtworkService.shared.warmUp(result, upTo: 1.2)
            guard search == latestSearch, !Task.isCancelled else { return }

            // Somebody else may have signed in meanwhile; the song is not theirs.
            if account == FirebaseManager.shared.currentUser?.uid {
                suggestionMood = mood
                suggestion = result
                HistoryManager.shared.addEntry(result, source: "discover")
            }
        } catch {
            guard search == latestSearch, !Task.isCancelled else { return }
            debugLog("Discover suggestion failed entirely. error=\(error.localizedDescription)")
            searchError = error
        }
        isLoading = false
    }
}
