import Foundation
import SwiftUI
import Combine
import FirebaseAuth

@MainActor
class HomeViewModel: ObservableObject {
    @Published private(set) var dailySuggestion: SongSuggestion?
    @Published private(set) var dailyMix: [SongSuggestion] = []
    @Published private(set) var isLoadingSuggestion = false
    @Published private(set) var isLoadingMix = false
    @Published private var pickError: Error?
    @Published private var mixError: Error?

    /// Worded when they are shown, so they follow the app language.
    var errorMessage: String? { message(for: pickError, request: .song) }
    var mixErrorMessage: String? { message(for: mixError, request: .mix) }

    private let mixSize = 5
    /// Mix songs do not enter the history, so they are remembered here; without
    /// it, a new mix could bring back the last one.
    private let maxMixHistory = 60

    /// When today's pick was found.
    private var suggestionDate: Date?
    private var suggestionTask: Task<Void, Never>?
    private var mixTask: Task<Void, Never>?
    private var noteTask: Task<Void, Never>?
    /// The app was in the background during the search, which may have run out
    /// of time there, so a failure is not shown before one more attempt.
    private var retriesPick = false
    private var retriesMix = false

    private var account: String {
        FirebaseManager.shared.currentUser?.uid ?? "signed-out"
    }

    private var cacheKey: String { "dailySuggestion.\(account)" }
    private var cacheDateKey: String { "dailySuggestionDate.\(account)" }
    private var cacheLanguageKey: String { "dailySuggestionLanguage.\(account)" }
    private var mixCacheKey: String { "dailyMix.\(account)" }
    private var mixTasteKey: String { "dailyMixTaste.\(account)" }
    private var mixHistoryKey: String { "dailyMixHistory.\(account)" }

    init() {
        loadCachedSuggestionIfToday()
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[HomeFlow] \(message)")
        #endif
    }

    // MARK: - Actions

    /// Fills in what is missing and replaces what belongs to another day or to
    /// a taste that has changed. Called whenever Home comes into view.
    func refreshIfNeeded(profile: Profile) {
        if let suggestionDate, !Calendar.current.isDateInToday(suggestionDate) {
            debugLog("A new day has started; clearing the old pick and mix")
            self.suggestionDate = nil
            dailySuggestion = nil
            dailyMix = []
            mixError = nil
        }

        if dailySuggestion == nil, suggestionTask == nil,
           let announced = NotificationManager.shared.songAnnouncedToday() {
            adopt(announced.song, language: announced.language)
        }

        guard let pick = dailySuggestion else {
            refreshSuggestion(profile: profile)
            return
        }

        let language = LanguageManager.shared.currentLanguage
        if let written = UserDefaults.standard.string(forKey: cacheLanguageKey), written != language {
            rewriteNote(of: pick, in: language, profile: profile)
        }
        if dailyMix.isEmpty || mixTasteHasChanged(for: profile) {
            refreshMix(profile: profile)
        }
    }

    /// Today's notification and widget have already named a song: that is the pick.
    private func adopt(_ song: SongSuggestion, language: String) {
        dailySuggestion = song
        suggestionDate = Date()
        cacheSuggestion(song, language: language)
        cacheDailyMix(dailyMix)
        HistoryManager.shared.addEntry(song, source: "daily")
        ArtworkService.shared.prefetch([song])
    }

    /// Called when the app goes to the background. A search that is running then
    /// often fails before the app is told that it is back.
    func suspend() {
        retriesPick = suggestionTask != nil
        retriesMix = mixTask != nil
    }

    /// Called when the app returns from the background.
    func resume(profile: Profile) {
        refreshIfNeeded(profile: profile)
        if retriesPick, pickError != nil { refreshSuggestion(profile: profile) }
        if retriesMix, mixError != nil { refreshMix(profile: profile) }
    }

    /// Finds a new pick, and builds the mix after it if there is none yet.
    /// While one is running, a second call only joins it.
    @discardableResult
    func refreshSuggestion(profile: Profile) -> Task<Void, Never> {
        if let suggestionTask { return suggestionTask }

        isLoadingSuggestion = true
        pickError = nil
        retriesPick = false
        let account = account
        // On its own task: pull-to-refresh cancels its task when the screen updates.
        let task = Task {
            await loadDailySuggestion(profile: profile)
            if pickError != nil, retriesPick, account == self.account {
                pickError = nil
                await loadDailySuggestion(profile: profile)
            }
            suggestionTask = nil
            isLoadingSuggestion = false

            // Somebody else may have signed in meanwhile.
            if account == self.account, dailySuggestion != nil, dailyMix.isEmpty {
                refreshMix(profile: profile)
            }
        }
        suggestionTask = task
        return task
    }

    /// Builds a new mix around today's pick.
    func refreshMix(profile: Profile) {
        guard mixTask == nil else { return }

        isLoadingMix = true
        mixError = nil
        retriesMix = false
        let account = account
        mixTask = Task {
            await loadDailyMix(profile: profile)
            if mixError != nil, retriesMix, account == self.account {
                mixError = nil
                await loadDailyMix(profile: profile)
            }
            mixTask = nil
            isLoadingMix = false
        }
    }

    /// Plans the daily notifications with the songs on screen.
    func scheduleNotifications(for profile: Profile) {
        if let dailySuggestion {
            NotificationManager.shared.scheduleDailyMusicRotation(
                for: profile,
                dailySuggestion: dailySuggestion,
                additionalSuggestions: dailyMix
            )
        } else {
            NotificationManager.shared.ensureDailyMusicNotification(for: profile)
        }
    }

    // MARK: - Loading

    /// The recommendation engine selects the song; its note is ready-made or written by AI.
    private func loadDailySuggestion(profile: Profile) async {
        debugLog("Starting daily suggestion. genres=\(profile.genres.count), songLanguage=\(profile.songLanguage.rawValue)")
        let account = account
        let language = LanguageManager.shared.currentLanguage

        do {
            let picked = try await RecommendationEngine.shared.dailySuggestion(
                profile: profile,
                interfaceLanguage: language,
                excluding: recentSongs()
            )
            debugLog("Daily suggestion selected: \(picked.stableKey)")

            // The cover loads while the commentary is written, so the card
            // arrives complete instead of filling in piece by piece.
            ArtworkService.shared.prefetch([picked])

            let commentary = await SongNotes.shared.note(for: picked, in: language)
            // Somebody else may have signed in meanwhile.
            guard account == self.account else { return }

            let suggestion = SongSuggestion(
                title: picked.title,
                artist: picked.artist,
                message: commentary ?? picked.message
            )
            dailySuggestion = suggestion
            suggestionDate = Date()
            cacheSuggestion(suggestion, language: language)
            HistoryManager.shared.addEntry(suggestion, source: "daily")

            // The mix must not repeat the song that just became today's pick.
            // It is stored in any case, or an older day's mix would come back
            // with this pick at the next launch.
            dailyMix.removeAll { $0.stableKey == suggestion.stableKey }
            cacheDailyMix(dailyMix)
            scheduleNotifications(for: profile)
        } catch {
            debugLog("Daily suggestion failed: \(error.localizedDescription)")
            pickError = error
        }
    }

    /// Writes the note of today's pick again after the app language has changed.
    private func rewriteNote(of pick: SongSuggestion, in language: String, profile: Profile) {
        guard noteTask == nil else { return }

        let account = account
        noteTask = Task {
            defer { noteTask = nil }
            let note = await SongNotes.shared.note(for: pick, in: language)
            // Without a note the old one stays, and Home asks again next time.
            guard let note, account == self.account,
                  dailySuggestion?.stableKey == pick.stableKey else { return }

            let suggestion = SongSuggestion(title: pick.title, artist: pick.artist, message: note)
            dailySuggestion = suggestion
            cacheSuggestion(suggestion, language: language)
            scheduleNotifications(for: profile)
        }
    }

    private func loadDailyMix(profile: Profile) async {
        debugLog("Starting daily mix. genres=\(profile.genres.count), songLanguage=\(profile.songLanguage.rawValue)")
        let account = account
        let language = LanguageManager.shared.currentLanguage

        do {
            let mix = try await RecommendationEngine.shared.dailyMix(
                profile: profile,
                interfaceLanguage: language,
                excluding: recentSongs(),
                count: mixSize
            )
            guard account == self.account else { return }

            // Today's pick may have changed while the mix was being built.
            let songs = mix.filter { $0.stableKey != dailySuggestion?.stableKey }
            debugLog("Daily mix built: count=\(songs.count)")

            ArtworkService.shared.prefetch(songs)
            rememberMix(songs)
            dailyMix = songs
            cacheDailyMix(songs)
            UserDefaults.standard.set(taste(of: profile, language: language), forKey: mixTasteKey)
            scheduleNotifications(for: profile)
        } catch {
            debugLog("Daily mix failed: \(error.localizedDescription)")
            mixError = error
        }
    }

    private func message(for error: Error?, request: RecommendationEngine.Request) -> String? {
        error.map {
            RecommendationEngine.userMessage(
                for: $0,
                request: request,
                isEnglish: LanguageManager.shared.currentLanguage == "en"
            )
        }
    }

    // MARK: - What not to repeat

    /// Songs the listener has just seen, most recent first.
    private func recentSongs(limit: Int = 120) -> [SongSuggestion] {
        let songs = [dailySuggestion].compactMap { $0 }
            + dailyMix
            + HistoryManager.shared.history.prefix(40).map(\.song)
            + storedSongs(forKey: mixHistoryKey)
            + FavoritesManager.shared.favorites

        var seenKeys = Set<String>()
        return Array(songs.filter { seenKeys.insert($0.stableKey).inserted }.prefix(limit))
    }

    private func rememberMix(_ mix: [SongSuggestion]) {
        store(Array((mix + storedSongs(forKey: mixHistoryKey)).prefix(maxMixHistory)), forKey: mixHistoryKey)
    }

    // MARK: - Taste

    /// What a mix depends on, so changed genres bring a new one. Its notes are
    /// written in the app language.
    private func taste(of profile: Profile, language: String) -> String {
        (profile.genres.sorted() + [profile.songLanguage.rawValue, language]).joined(separator: "|")
    }

    private func mixTasteHasChanged(for profile: Profile) -> Bool {
        guard let stored = UserDefaults.standard.string(forKey: mixTasteKey) else { return false }
        return stored != taste(of: profile, language: LanguageManager.shared.currentLanguage)
    }

    // MARK: - Cache

    private func loadCachedSuggestionIfToday() {
        guard let savedDate = UserDefaults.standard.object(forKey: cacheDateKey) as? Date,
              Calendar.current.isDateInToday(savedDate),
              let data = UserDefaults.standard.data(forKey: cacheKey),
              let suggestion = try? JSONDecoder().decode(SongSuggestion.self, from: data)
        else {
            debugLog("No valid daily cache for today")
            return
        }

        dailySuggestion = suggestion
        suggestionDate = savedDate
        dailyMix = storedSongs(forKey: mixCacheKey)
        debugLog("Loaded from cache: \(suggestion.stableKey), mix count=\(dailyMix.count)")
    }

    private func cacheSuggestion(_ suggestion: SongSuggestion, language: String) {
        guard let data = try? JSONEncoder().encode(suggestion) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
        UserDefaults.standard.set(suggestionDate ?? Date(), forKey: cacheDateKey)
        UserDefaults.standard.set(language, forKey: cacheLanguageKey)
    }

    private func cacheDailyMix(_ mix: [SongSuggestion]) {
        store(mix, forKey: mixCacheKey)
    }

    private func store(_ songs: [SongSuggestion], forKey key: String) {
        guard let data = try? JSONEncoder().encode(songs) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func storedSongs(forKey key: String) -> [SongSuggestion] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let songs = try? JSONDecoder().decode([SongSuggestion].self, from: data) else { return [] }
        return songs
    }
}
