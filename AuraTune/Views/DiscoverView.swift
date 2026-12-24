import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject var firebaseManager: FirebaseManager
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var historyManager: HistoryManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var viewModel = DiscoverViewModel()
    @State private var selectedSongLanguageOverride: SongLanguagePreference?
    /// The mood the result sheet is open on; nil while the sheet is closed.
    @State private var sheetMood: Mood?
    /// What the search that is running, or ran last, was asked for.
    @State private var searchedMood: Mood?
    @State private var searchedLanguage: SongLanguagePreference?
    @State private var searchTask: Task<Void, Never>?

    private static let pageAnimation = Animation.spring(response: 0.36, dampingFraction: 0.8)

    private let moodColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var selectedSongLanguage: SongLanguagePreference {
        selectedSongLanguageOverride ?? firebaseManager.userProfile?.songLanguage ?? .random
    }

    /// Whether what is selected now is what is being searched for.
    private var isSearching: Bool {
        guard let mood = viewModel.selectedMood else { return false }
        return isSearching(for: mood)
    }

    private func isSearching(for mood: Mood) -> Bool {
        viewModel.isLoading && searchedMood == mood && searchedLanguage == selectedSongLanguage
    }

    var body: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Mood" : "Ruh hali",
            title: isEnglish ? "Discover" : "Keşfet",
            subtitle: isEnglish
                ? "Choose how you feel. We'll find the song."
                : "Nasıl hissettiğini seç, şarkını bulalım.",
            palette: viewModel.selectedMood?.palette ?? .dusk
        ) {
            if let error = viewModel.errorMessage {
                errorBanner(error)
            }

            moodGrid
            languageSection

            if let song = viewModel.suggestion {
                latestSection(song)
            }

            let recent = recentDiscoveries
            if !recent.isEmpty {
                recentSection(recent)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Comes up once there is a mood to search for.
            if viewModel.selectedMood != nil {
                AuraBottomBar {
                    findButton
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Self.pageAnimation, value: viewModel.suggestion)
        .animation(Self.pageAnimation, value: viewModel.errorMessage)
        .sheet(item: $sheetMood) { (mood: Mood) in
            DiscoverResultSheet(viewModel: viewModel, mood: mood) {
                search(for: mood)
            }
        }
        .onChange(of: router.sheetCloseRequests) { _, _ in
            sheetMood = nil
        }
        .onAppear(perform: consumePendingMood)
        .onChange(of: router.pendingMoodKey) { _, _ in
            consumePendingMood()
        }
        .onChange(of: firebaseManager.userProfile?.songLanguage) { _, _ in
            selectedSongLanguageOverride = nil
        }
    }

    // MARK: - Moods

    private var moodGrid: some View {
        // One mood per row once large text would cut their names.
        LazyVGrid(
            columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : moodColumns,
            spacing: 12
        ) {
            ForEach(Mood.all) { (mood: Mood) in
                DiscoverMoodCard(
                    mood: mood,
                    isEnglish: isEnglish,
                    isSelected: viewModel.selectedMood == mood
                ) {
                    toggle(mood)
                }
            }
        }
    }

    // MARK: - Song language

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "Only for this discovery" : "Yalnızca bu keşif için",
                title: isEnglish ? "Song language" : "Şarkı dili"
            )

            AuraFlowLayout(spacing: 8) {
                ForEach(SongLanguagePreference.allCases) { (option: SongLanguagePreference) in
                    AuraChip(
                        title: option.title(isEnglish: isEnglish),
                        isSelected: selectedSongLanguage == option
                    ) {
                        selectLanguage(option)
                    }
                }
            }
        }
    }

    // MARK: - Latest find

    /// What the page keeps of a failed search once the sheet is closed.
    private func errorBanner(_ message: String) -> some View {
        // A mood taken back while the search ran leaves nothing to retry.
        let retryTitle: String? = viewModel.selectedMood == nil
            ? nil
            : (isEnglish ? "Retry" : "Tekrar dene")

        return AuraBanner(kind: .error, message: message, actionTitle: retryTitle, action: findSong)
            .transition(.opacity)
    }

    private func latestSection(_ song: SongSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: latestEyebrow,
                title: isEnglish ? "Your latest find" : "Son bulduğun"
            )

            SongRow(song: song)
                .auraCard(padding: 14)
        }
        .transition(.opacity)
    }

    /// The mood and the song language the latest find was searched with.
    private var latestEyebrow: String {
        let language = (searchedLanguage ?? selectedSongLanguage).title(isEnglish: isEnglish)
        guard let mood = viewModel.suggestionMood else { return language }
        return "\(mood.name(isEnglish: isEnglish)) · \(language)"
    }

    // MARK: - Recent discoveries

    /// The newest mood searches in the history: each song once, and without
    /// the one already shown as the latest find.
    private var recentDiscoveries: [HistoryEntry] {
        var seen = Set<String>()
        if let latest = viewModel.suggestion {
            seen.insert(latest.stableKey)
        }

        var entries: [HistoryEntry] = []
        for entry in historyManager.history where entry.source == "discover" {
            guard seen.insert(entry.song.stableKey).inserted else { continue }
            entries.append(entry)
            if entries.count == 5 { break }
        }
        return entries
    }

    private func recentSection(_ entries: [HistoryEntry]) -> some View {
        let formatter = relativeTimeFormatter
        let now = Date()

        return VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "History" : "Geçmiş",
                title: isEnglish ? "Recent discoveries" : "Son keşifler"
            ) {
                AuraSectionAction(
                    title: isEnglish ? "All" : "Tümü",
                    systemImage: "chevron.right",
                    iconTrailing: true
                ) {
                    router.openLibrary(.history)
                }
                .accessibilityHint(isEnglish ? "Opens your history" : "Geçmişini açar")
            }

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    SongRow(
                        song: entry.song,
                        caption: formatter.localizedString(for: entry.timestamp, relativeTo: now)
                    )

                    if index < entries.count - 1 {
                        AuraDivider(leading: 60)
                    }
                }
            }
            .auraCard(padding: 14)
        }
        .transition(.opacity)
    }

    /// "2 hours ago", "Yesterday": when a song was found, in the app's language.
    private var relativeTimeFormatter: RelativeDateTimeFormatter {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: languageManager.currentLanguage)
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .beginningOfSentence
        return formatter
    }

    // MARK: - Main action

    private var findButton: some View {
        Button(action: findSong) {
            HStack(spacing: 8) {
                if isSearching {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.auraInkFaint)
                } else {
                    Image(systemName: "sparkles")
                }
                Text(isSearching
                     ? (isEnglish ? "Finding your song…" : "Şarkın aranıyor…")
                     : (isEnglish ? "Find my song" : "Şarkımı bul"))
            }
        }
        .buttonStyle(AuraPrimaryButtonStyle())
        .disabled(isSearching)
    }

    // MARK: - Actions

    private func toggle(_ mood: Mood) {
        AuraHaptics.select()
        withAnimation(Self.pageAnimation) {
            // Tapping the selected mood again takes the selection back.
            viewModel.selectedMood = viewModel.selectedMood == mood ? nil : mood
            viewModel.clearResult()
        }
    }

    private func selectLanguage(_ option: SongLanguagePreference) {
        if option != selectedSongLanguage {
            AuraHaptics.select()
        }
        withAnimation(Self.pageAnimation) {
            selectedSongLanguageOverride = option
            viewModel.clearResult()
        }
    }

    private func findSong() {
        guard let mood = viewModel.selectedMood else { return }
        AuraHaptics.tap()
        search(for: mood)
    }

    /// Opens the result sheet and looks for a song for `mood`. If that very
    /// search is still running the sheet joins it; any other one gives way.
    private func search(for mood: Mood) {
        if viewModel.selectedMood != mood {
            viewModel.selectedMood = mood
        }

        guard !isSearching(for: mood) else {
            sheetMood = mood
            return
        }

        let genres = firebaseManager.userProfile?.genres ?? []
        let platform = MusicPlatform(profileValue: firebaseManager.userProfile?.platform)
        let interfaceLanguage = languageManager.currentLanguage
        let songLanguage = selectedSongLanguage

        // Cleared before the sheet opens, so it starts on the search and
        // never on the previous result.
        viewModel.clearResult()
        searchedMood = mood
        searchedLanguage = songLanguage
        sheetMood = mood

        searchTask?.cancel()
        searchTask = Task {
            await viewModel.fetchSuggestion(
                for: mood,
                genres: genres,
                interfaceLanguage: interfaceLanguage,
                songLanguagePreference: songLanguage,
                platform: platform
            )
        }
    }

    /// A mood tapped on another tab arrives through the router: select it and
    /// search straight away.
    private func consumePendingMood() {
        guard let key = router.pendingMoodKey else { return }
        router.pendingMoodKey = nil
        guard let mood = Mood.named(key) else { return }
        // The language chosen here was meant for the last discovery only, and
        // the other tab does not show it.
        selectedSongLanguageOverride = nil
        search(for: mood)
    }
}

// MARK: - Mood card

/// One mood painted in its own aura. The selected card wears a white ring and
/// a check.
private struct DiscoverMoodCard: View {
    let mood: Mood
    let isEnglish: Bool
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(AuraPressStyle())
        .scaleEffect(isSelected ? 1.03 : 1)
        .shadow(color: mood.palette.blobs[0].opacity(isSelected ? 0.36 : 0), radius: 12, y: 6)
        .accessibilityLabel(mood.name(isEnglish: isEnglish))
        .accessibilityHint(mood.tagline(isEnglish: isEnglish))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: mood.symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(height: 28, alignment: .top)

            Spacer(minLength: 12)

            Text(mood.name(isEnglish: isEnglish))
                .font(.auraTitle3)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(mood.tagline(isEnglish: isEnglish))
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.85)
                .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .background {
            ZStack {
                AuraBackdrop(palette: mood.palette)
                AuraLegibilityScrim()
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                Color.white.opacity(isSelected ? 1 : 0.12),
                lineWidth: isSelected ? 2.5 : 1
            )
        }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                checkBadge
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .contentShape(shape)
        .environment(\.colorScheme, .dark)
    }

    private var checkBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(Color(rgb: 0x15141A))
            .frame(width: 24, height: 24)
            .background(Color.white, in: Circle())
            .padding(12)
    }
}
