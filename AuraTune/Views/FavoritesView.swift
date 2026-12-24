import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var favoritesManager: FavoritesManager
    @EnvironmentObject var historyManager: HistoryManager
    @EnvironmentObject private var router: AppRouter

    @State private var section: AppRouter.LibrarySection = .liked
    @State private var query = ""
    @State private var showClearHistoryConfirmation = false
    @FocusState private var isSearchFocused: Bool

    /// A list this short fits on one screen, where a search field would only add clutter.
    private static let searchThreshold = 5
    private static let listAnimation = Animation.spring(response: 0.36, dampingFraction: 0.85)
    /// Results give way to "no results", and back, with a short fade while typing.
    private static let searchAnimation = Animation.easeOut(duration: 0.2)

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var appLocale: Locale { Locale(identifier: languageManager.currentLanguage) }

    private var librarySummary: String {
        if isEnglish {
            return "\(favoritesManager.favorites.count) liked · \(historyManager.history.count) in history"
        }
        return "\(favoritesManager.favorites.count) beğeni · \(historyManager.history.count) geçmiş öneri"
    }

    var body: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Collection" : "Koleksiyon",
            title: isEnglish ? "Library" : "Kütüphane",
            subtitle: librarySummary,
            palette: .rose,
            spacing: 24
        ) {
            controls
            sectionContent
        }
        .alert(
            isEnglish ? "Clear history?" : "Geçmiş temizlensin mi?",
            isPresented: $showClearHistoryConfirmation
        ) {
            Button(isEnglish ? "Cancel" : "Vazgeç", role: .cancel) {}
            Button(isEnglish ? "Clear" : "Temizle", role: .destructive) {
                withAnimation(Self.listAnimation) {
                    historyManager.clearHistory()
                }
            }
        } message: {
            Text(isEnglish
                ? "All past recommendations will be removed."
                : "Tüm geçmiş öneriler kaldırılacak.")
        }
        .onAppear {
            consumePendingSection()
        }
        .onChange(of: router.pendingLibrarySection) { _, _ in
            consumePendingSection()
        }
        .onChange(of: showsSearch) { _, isShown in
            // Drop what was typed, or it would come back with the field later.
            if !isShown { query = "" }
        }
        .onDisappear {
            // Switching tabs while typing must not leave the keyboard up.
            isSearchFocused = false
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 12) {
            AuraSegmentedControl(selection: sectionBinding, segments: segments)

            if showsSearch {
                searchField
                    .transition(.opacity)
            }
        }
    }

    private var segments: [AuraSegment<AppRouter.LibrarySection>] {
        [
            AuraSegment(
                value: .liked,
                title: isEnglish ? "Liked" : "Beğenilenler",
                systemImage: "heart.fill",
                count: favoritesManager.favorites.count
            ),
            AuraSegment(
                value: .history,
                title: isEnglish ? "History" : "Geçmiş",
                systemImage: "clock.arrow.circlepath",
                count: historyManager.history.count
            )
        ]
    }

    /// Sends the control through `select(_:)`, so the query resets in the same
    /// update as the switch and never filters the other list.
    private var sectionBinding: Binding<AppRouter.LibrarySection> {
        Binding(
            get: { section },
            set: { (newSection: AppRouter.LibrarySection) in select(newSection) }
        )
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(isSearchFocused ? Color.auraAccent : Color.auraInkFaint)
                .frame(width: 20)
                .accessibilityHidden(true)

            TextField(
                searchPrompt,
                text: $query,
                prompt: Text(searchPrompt).foregroundStyle(Color.auraInkFaint)
            )
            .focused($isSearchFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .accessibilityAddTraits(.isSearchField)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(Color.auraInkFaint)
                        .frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AuraPressStyle(scale: 0.9))
                .accessibilityLabel(isEnglish ? "Clear search" : "Aramayı temizle")
                // Lines the glyph up with the field's inset; the 44 pt target reaches into its padding.
                .padding(.trailing, -12)
            }
        }
        .auraInput(isFocused: isSearchFocused)
        .contentShape(Rectangle())
        .onTapGesture {
            isSearchFocused = true
        }
    }

    private var searchPrompt: String {
        isEnglish ? "Search songs or artists" : "Şarkı veya sanatçı ara"
    }

    // MARK: - Sections

    /// ZStacks here and below, so the outgoing and incoming states cross-fade
    /// in place instead of stacking under each other while the transition runs.
    private var sectionContent: some View {
        ZStack(alignment: .top) {
            switch section {
            case .liked:
                likedSection
                    .transition(sectionTransition(drift: -16))
            case .history:
                historySection
                    .transition(sectionTransition(drift: 16))
            }
        }
    }

    /// A cross-fade with a slight drift from the side of the chosen segment.
    private func sectionTransition(drift: CGFloat) -> AnyTransition {
        AnyTransition.asymmetric(
            insertion: AnyTransition.opacity.combined(with: AnyTransition.offset(x: drift)),
            removal: AnyTransition.opacity
        )
    }

    // MARK: - Liked songs

    private var likedSection: some View {
        ZStack(alignment: .top) {
            if favoritesManager.favorites.isEmpty {
                likedEmptyState
                    .transition(.opacity)
            } else {
                likedList
                    .transition(.opacity)
            }
        }
    }

    private var likedList: some View {
        let songs = visibleFavorites

        return VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "Newest first" : "En yeni önce",
                title: isEnglish ? "Liked songs" : "Beğenilen şarkılar"
            )

            ZStack(alignment: .top) {
                if songs.isEmpty {
                    noResultsState
                        .transition(.opacity)
                } else {
                    likedCard(songs)
                        .transition(.opacity)
                }
            }
            .animation(Self.searchAnimation, value: songs.isEmpty)
        }
    }

    /// Lazy, because every row that appears looks its artwork up.
    private func likedCard(_ songs: [SongSuggestion]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(songs.enumerated()), id: \.element.stableKey) { index, song in
                SongRow(song: song, showsFavorite: false) {
                    likedMenu(for: song)
                }

                if index < songs.count - 1 {
                    AuraDivider(leading: 60)
                }
            }
        }
        .auraCard(padding: 14)
    }

    private var likedEmptyState: some View {
        AuraEmptyStateView(
            systemImage: "heart.fill",
            title: isEnglish ? "No liked songs yet" : "Henüz beğenilen şarkı yok",
            message: isEnglish
                ? "Songs you heart from Home or Discover appear here."
                : "Ana sayfada veya Keşfet'te beğendiğin şarkılar burada görünür.",
            palette: .rose,
            actionTitle: isEnglish ? "Discover songs" : "Şarkı keşfet",
            action: { router.openDiscover() }
        )
        .auraCard(padding: 0)
    }

    // MARK: - History

    private var historySection: some View {
        ZStack(alignment: .top) {
            if historyManager.history.isEmpty {
                historyEmptyState
                    .transition(.opacity)
            } else {
                historyList
                    .transition(.opacity)
            }
        }
    }

    private var historyList: some View {
        let groups = historyGroups
        let timeFormatter = historyTimeFormatter

        return VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "Across every discovery" : "Tüm keşiflerinden",
                title: isEnglish ? "Recommendation history" : "Öneri geçmişi"
            ) {
                AuraSectionAction(
                    title: isEnglish ? "Clear" : "Temizle",
                    systemImage: "trash"
                ) {
                    showClearHistoryConfirmation = true
                }
                .accessibilityLabel(isEnglish ? "Clear history" : "Geçmişi temizle")
            }

            ZStack(alignment: .top) {
                if groups.isEmpty {
                    noResultsState
                        .transition(.opacity)
                } else {
                    // Lazy by day, so covers are only looked up for the days on screen.
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(groups) { group in
                            daySection(group, timeFormatter: timeFormatter)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .animation(Self.searchAnimation, value: groups.isEmpty)
        }
    }

    private func daySection(_ group: LibraryDayGroup, timeFormatter: DateFormatter) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(group.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.auraInkSoft)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                    SongRow(
                        song: entry.song,
                        caption: historyCaption(entry, formatter: timeFormatter),
                        showsFavorite: false
                    ) {
                        historyMenu(for: entry)
                    }

                    if index < group.entries.count - 1 {
                        AuraDivider(leading: 60)
                    }
                }
            }
            .auraCard(padding: 14)
        }
    }

    private var historyEmptyState: some View {
        AuraEmptyStateView(
            systemImage: "clock.arrow.circlepath",
            title: isEnglish ? "No listening history" : "Henüz geçmiş yok",
            message: isEnglish
                ? "Daily and mood-based recommendations appear here."
                : "Günlük ve ruh haline göre öneriler burada görünür.",
            palette: .dusk
        )
        .auraCard(padding: 0)
    }

    /// The visible history by calendar day, newest day first. Entries keep the
    /// manager's order inside a day.
    private var historyGroups: [LibraryDayGroup] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: visibleHistory) { (entry: HistoryEntry) -> Date in
            calendar.startOfDay(for: entry.timestamp)
        }

        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.dateStyle = .full
        formatter.timeStyle = .none

        return byDay.keys.sorted(by: >).map { (day: Date) -> LibraryDayGroup in
            LibraryDayGroup(
                day: day,
                title: dayTitle(for: day, calendar: calendar, formatter: formatter),
                entries: byDay[day] ?? []
            )
        }
    }

    private func dayTitle(for day: Date, calendar: Calendar, formatter: DateFormatter) -> String {
        if calendar.isDateInToday(day) { return isEnglish ? "Today" : "Bugün" }
        if calendar.isDateInYesterday(day) { return isEnglish ? "Yesterday" : "Dün" }
        return formatter.string(from: day)
    }

    private var historyTimeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }

    /// Where the song came from and when; its day is the heading of the card.
    private func historyCaption(_ entry: HistoryEntry, formatter: DateFormatter) -> String {
        "\(sourceLabel(entry.source)) · \(formatter.string(from: entry.timestamp))"
    }

    private func sourceLabel(_ source: String) -> String {
        switch source {
        case "discover": return isEnglish ? "Discover" : "Keşfet"
        case "mix": return "Daily Mix"
        default: return isEnglish ? "Daily pick" : "Günün önerisi"
        }
    }

    // MARK: - Row menus

    private func likedMenu(for song: SongSuggestion) -> some View {
        rowMenu {
            Button(role: .destructive) {
                toggleLiked(song)
            } label: {
                Label(
                    isEnglish ? "Remove from liked" : "Beğenilenlerden çıkar",
                    systemImage: "heart.slash"
                )
            }
        }
    }

    private func historyMenu(for entry: HistoryEntry) -> some View {
        let isLiked = favoritesManager.isFavorite(entry.song)
        let likeTitle: String = isLiked
            ? (isEnglish ? "Remove from liked" : "Beğenilenlerden çıkar")
            : (isEnglish ? "Add to liked" : "Beğenilenlere ekle")

        return rowMenu {
            Button {
                toggleLiked(entry.song)
            } label: {
                Label(likeTitle, systemImage: isLiked ? "heart.slash" : "heart")
            }

            Button(role: .destructive) {
                removeFromHistory(entry)
            } label: {
                Label(isEnglish ? "Remove from history" : "Geçmişten kaldır", systemImage: "trash")
            }
        }
    }

    private func rowMenu<Items: View>(@ViewBuilder items: () -> Items) -> some View {
        Menu {
            items()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: AuraLayout.minTap * 0.38, weight: .semibold))
                .foregroundStyle(Color.auraInkSoft)
                .frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(isEnglish ? "More options" : "Diğer seçenekler")
        // Pulls the glyph toward the card's edge; the 44 pt target reaches into the card's padding.
        .padding(.trailing, -8)
    }

    // MARK: - Search

    private var showsSearch: Bool {
        switch section {
        case .liked: return favoritesManager.favorites.count > Self.searchThreshold
        case .history: return historyManager.history.count > Self.searchThreshold
        }
    }

    /// Inactive while the field is hidden, so a leftover query never filters a list.
    private var search: LibrarySearch {
        LibrarySearch(query: showsSearch ? query : "", locale: appLocale)
    }

    private var visibleFavorites: [SongSuggestion] {
        let matcher = search
        guard matcher.isActive else { return favoritesManager.favorites }
        return favoritesManager.favorites.filter { (song: SongSuggestion) -> Bool in
            matcher.matches(song)
        }
    }

    private var visibleHistory: [HistoryEntry] {
        let matcher = search
        guard matcher.isActive else { return historyManager.history }
        return historyManager.history.filter { (entry: HistoryEntry) -> Bool in
            matcher.matches(entry.song)
        }
    }

    private var noResultsState: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)

        return AuraEmptyStateView(
            systemImage: "magnifyingglass",
            title: isEnglish ? "No results" : "Sonuç bulunamadı",
            message: isEnglish
                ? "No song or artist matches “\(term)”."
                : "“\(term)” ile eşleşen şarkı veya sanatçı yok.",
            palette: .slate,
            actionTitle: isEnglish ? "Clear search" : "Aramayı temizle",
            action: {
                withAnimation(Self.searchAnimation) {
                    query = ""
                }
            }
        )
        .auraCard(padding: 0)
    }

    // MARK: - Actions

    private func select(_ newSection: AppRouter.LibrarySection) {
        guard newSection != section else { return }
        section = newSection
        query = ""
        isSearchFocused = false
    }

    /// Another tab can ask for a section through the router; honour it once.
    private func consumePendingSection() {
        guard let pending = router.pendingLibrarySection else { return }
        router.pendingLibrarySection = nil
        select(pending)
    }

    private func toggleLiked(_ song: SongSuggestion) {
        if favoritesManager.isFavorite(song) {
            AuraHaptics.tap()
        } else {
            AuraHaptics.success()
        }
        withAnimation(Self.listAnimation) {
            favoritesManager.toggleFavorite(song)
        }
    }

    /// `removeEntry(at:)` takes offsets into the full history, not into a day
    /// or a search result, so the entry is looked up by its id first.
    private func removeFromHistory(_ entry: HistoryEntry) {
        guard let index = historyManager.history.firstIndex(where: { $0.id == entry.id }) else { return }
        AuraHaptics.tap()
        withAnimation(Self.listAnimation) {
            historyManager.removeEntry(at: IndexSet(integer: index))
        }
    }
}

// MARK: - Supporting types

/// One calendar day of the suggestion history.
private struct LibraryDayGroup: Identifiable {
    let day: Date
    let title: String
    let entries: [HistoryEntry]

    var id: Date { day }
}

/// Matches songs against what the listener typed, ignoring case and accents
/// in the app's language.
private struct LibrarySearch {
    private let terms: [String]
    private let locale: Locale

    init(query: String, locale: Locale) {
        self.locale = locale
        self.terms = Self.key(query, locale: locale)
            .split(whereSeparator: \.isWhitespace)
            .map { (word: Substring) -> String in String(word) }
    }

    var isActive: Bool { !terms.isEmpty }

    /// Every typed word has to appear in the title or the artist, so both
    /// "weeknd" and "blinding weeknd" find the same song.
    func matches(_ song: SongSuggestion) -> Bool {
        let haystack = Self.key("\(song.title) \(song.artist)", locale: locale)
        return terms.allSatisfy { (term: String) -> Bool in
            haystack.contains(term)
        }
    }

    /// Turkish folding turns "I" into "ı", which would hide "Imagine" from a
    /// search for "imagine", so the dotless ı is merged with i afterwards.
    private static func key(_ text: String, locale: Locale) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
            .replacingOccurrences(of: "ı", with: "i")
    }
}
