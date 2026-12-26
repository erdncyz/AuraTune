import Combine
import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var firebaseManager: FirebaseManager
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var favoritesManager: FavoritesManager
    @EnvironmentObject var historyManager: HistoryManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var viewModel = HomeViewModel()
    @State private var pageWidth: CGFloat = 0
    @State private var wasInBackground = false
    @ScaledMetric(relativeTo: .headline) private var moodTileWidth: CGFloat = 124
    @ScaledMetric(relativeTo: .headline) private var moodTileHeight: CGFloat = 104
    /// As wide as the numbers `SongRow` puts before a cover.
    @ScaledMetric(relativeTo: .footnote) private var mixIndexWidth: CGFloat = AuraLayout.songIndexWidth

    @ObservedObject private var social = SocialManager.shared
    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if isEnglish {
            switch hour {
            case 5..<12: return "Good morning"
            case 12..<17: return "Good afternoon"
            case 17..<21: return "Good evening"
            default: return "Good night"
            }
        }

        switch hour {
        case 5..<12: return "Günaydın"
        case 12..<17: return "İyi öğlenler"
        case 17..<21: return "İyi akşamlar"
        default: return "İyi geceler"
        }
    }

    private var displayName: String {
        firebaseManager.userProfile?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private var title: String {
        displayName.isEmpty ? greeting : "\(greeting), \(displayName)"
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: languageManager.currentLanguage)
        formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return formatter.string(from: Date())
    }

    var body: some View {
        AuraScreen(
            eyebrow: formattedDate,
            title: title,
            compactTitle: isEnglish ? "Today" : "Bugün",
            palette: .timeOfDay()
        ) {
            // One above the other leaves very large text the width it needs.
            let buttons = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            buttons {
                NotificationBell()
                profileButton
            }
        } content: {
            todaySection

            if let error = viewModel.errorMessage {
                AuraBanner(
                    kind: .error,
                    message: error,
                    actionTitle: isEnglish ? "Retry" : "Tekrar dene",
                    action: fetchSuggestion
                )
                .padding(.top, 16 - AuraLayout.sectionSpacing)
            }

            moodSection
            dailyMixSection

            if !recentSongs.isEmpty {
                recentSection
            }

            widgetSection
            ritualCard
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .refreshable {
            guard let profile = firebaseManager.userProfile else { return }
            await viewModel.refreshSuggestion(profile: profile).value
        }
        .onAppear {
            if let profile = firebaseManager.userProfile {
                viewModel.scheduleNotifications(for: profile)
            }
            refreshIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
                viewModel.suspend()
            }
            guard phase == .active, let profile = firebaseManager.userProfile else { return }
            if wasInBackground {
                wasInBackground = false
                viewModel.resume(profile: profile)
            } else {
                viewModel.refreshIfNeeded(profile: profile)
            }
        }
        .onChange(of: viewModel.dailySuggestion, initial: true) { _, song in
            SocialManager.shared.homeSong = song
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: RunLoop.main)
        ) { _ in
            refreshIfNeeded()
        }
    }

    // MARK: - Header

    private var profileButton: some View {
        Button {
            AuraHaptics.select()
            router.selectedTab = .profile
        } label: {
            Text(social.card?.emoji ?? initials)
                .font(social.card?.emoji == nil ? .system(.headline, design: .serif) : .system(size: 25))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background {
                    AuraBackdrop(palette: .sunrise)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 5)
                }
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5)
                }
                .contentShape(Circle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.92))
        .accessibilityLabel(isEnglish ? "Profile" : "Profil")
    }

    private var initials: String {
        guard let first = displayName.first else { return "♪" }
        return String(first).uppercased(with: Locale(identifier: languageManager.currentLanguage))
    }

    // MARK: - Today's pick

    private var todaySection: some View {
        ZStack(alignment: .top) {
            if let suggestion = viewModel.dailySuggestion {
                SongHeroCard(
                    song: suggestion,
                    eyebrow: isEnglish ? "Today's pick" : "Günün önerisi"
                ) {
                    refreshButton
                }
                .transition(.opacity)
            } else if viewModel.isLoadingSuggestion {
                SongHeroSkeleton(
                    title: isEnglish ? "Finding today's track" : "Günün şarkısı seçiliyor",
                    message: isEnglish ? "This can take a moment." : "Bu işlem kısa bir süre alabilir.",
                    palette: .timeOfDay()
                )
                .transition(.opacity)
            } else {
                emptyPick
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: viewModel.dailySuggestion == nil)
        .animation(.easeInOut(duration: 0.35), value: viewModel.isLoadingSuggestion)
    }

    private var refreshButton: some View {
        Button {
            // Not disabled while it works: a disabled button lets the tap fall
            // through to the card, which would open the song.
            guard !viewModel.isLoadingSuggestion else { return }
            AuraHaptics.tap()
            fetchSuggestion()
        } label: {
            ZStack {
                if viewModel.isLoadingSuggestion {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
            .background(Color.black.opacity(0.24), in: Circle())
            .overlay {
                Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            }
            .contentShape(Circle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.9))
        .accessibilityLabel(isEnglish ? "Refresh suggestion" : "Öneriyi yenile")
        .accessibilityValue(
            viewModel.isLoadingSuggestion ? (isEnglish ? "Refreshing" : "Yenileniyor") : ""
        )
    }

    private var emptyPick: some View {
        VStack(alignment: .leading, spacing: 0) {
            AuraOnAuraBadge(
                text: isEnglish ? "Today's pick" : "Günün önerisi",
                systemImage: "sun.max.fill"
            )

            Text(isEnglish ? "Your daily pick awaits" : "Günlük önerin seni bekliyor")
                .font(.auraTitle1)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 56)

            Text(isEnglish
                 ? "One song a day, shaped by the genres you love."
                 : "Her gün bir şarkı, sevdiğin türlere göre seçilir.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            Button(action: fetchSuggestion) {
                Label(isEnglish ? "Find my song" : "Şarkımı bul", systemImage: "sparkles")
            }
            .buttonStyle(AuraOnAuraButtonStyle())
            .padding(.top, 24)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                AuraBackdrop(palette: .timeOfDay(), animated: true)
                AuraLegibilityScrim()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 24, y: 14)
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Moods

    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "Discover" : "Keşfet",
                title: isEnglish ? "How do you feel?" : "Nasıl hissediyorsun?"
            ) {
                AuraSectionAction(
                    title: isEnglish ? "All" : "Tümü",
                    systemImage: "chevron.right",
                    iconTrailing: true
                ) {
                    router.openDiscover()
                }
            }

            shelf {
                HStack(spacing: 12) {
                    ForEach(Mood.all) { mood in
                        moodTile(mood)
                    }
                }
                .padding(.vertical, 4)
            }
            .padding(.vertical, -4)
        }
    }

    /// A row that begins at the edge of the column and scrolls across the whole
    /// page: on iPad it runs on past the column instead of being cut off.
    private func shelf<Row: View>(@ViewBuilder _ row: () -> Row) -> some View {
        let columnInset = max(0, (pageWidth - AuraLayout.contentMaxWidth) / 2)

        return ScrollView(.horizontal) { row() }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, AuraLayout.pagePadding + columnInset, for: .scrollContent)
            // As wide as the page, because only what lies inside can be tapped.
            .containerRelativeFrame(.horizontal)
            // Keeps the column at its own width.
            .frame(minWidth: 0, maxWidth: .infinity)
    }

    private func moodTile(_ mood: Mood) -> some View {
        Button {
            AuraHaptics.select()
            router.openDiscover(moodKey: mood.nameKey)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: mood.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(height: 26, alignment: .top)

                Spacer(minLength: 0)

                Text(mood.name(isEnglish: isEnglish))
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(width: min(moodTileWidth, 220), height: min(moodTileHeight, 184), alignment: .leading)
            .background {
                ZStack {
                    AuraBackdrop(palette: mood.palette)
                    AuraLegibilityScrim()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(AuraPressStyle())
        .accessibilityLabel(mood.name(isEnglish: isEnglish))
        .accessibilityHint(isEnglish ? "Finds a song for this mood" : "Bu ruh haline göre şarkı bulur")
    }

    // MARK: - Daily mix

    private var dailyMixSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                // Written in capitals: Turkish upper-casing would dot the I's.
                eyebrow: "DAILY MIX",
                title: isEnglish ? "More for your queue" : "Sıran için daha fazlası"
            ) {
                if !viewModel.dailyMix.isEmpty {
                    AuraSectionAction(
                        title: isEnglish ? "Refresh" : "Yenile",
                        systemImage: "arrow.clockwise",
                        isBusy: viewModel.isLoadingMix,
                        action: refreshMix
                    )
                    .accessibilityLabel(isEnglish ? "Refresh mix" : "Mix'i yenile")
                }
            }

            if viewModel.isLoadingMix || (viewModel.isLoadingSuggestion && viewModel.dailyMix.isEmpty) {
                VStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { index in
                        SongRowSkeleton()
                        if index < 4 { AuraDivider(leading: 60) }
                    }
                }
                .auraCard(padding: 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isEnglish ? "Building your mix" : "Mix'in hazırlanıyor")
            } else if !viewModel.dailyMix.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.dailyMix.enumerated()), id: \.element.stableKey) { index, song in
                        SongRow(song: song, index: index + 1)
                        if index < viewModel.dailyMix.count - 1 {
                            AuraDivider(leading: dynamicTypeSize.isAccessibilitySize ? 60 : 72 + mixIndexWidth)
                        }
                    }
                }
                .auraCard(padding: 14)

                // The mix on screen stays when a new one could not be built.
                if let error = viewModel.mixErrorMessage {
                    AuraBanner(
                        kind: .error,
                        message: error,
                        actionTitle: isEnglish ? "Retry" : "Tekrar dene",
                        action: refreshMix
                    )
                }
            } else if let error = viewModel.mixErrorMessage {
                mixPlaceholder(
                    icon: "exclamationmark.circle",
                    message: error,
                    buttonTitle: isEnglish ? "Try again" : "Tekrar dene",
                    action: refreshMix
                )
            } else if viewModel.dailySuggestion != nil {
                mixPlaceholder(
                    icon: "music.note.list",
                    message: isEnglish ? "Your mix is ready to be built." : "Mix'in oluşturulmaya hazır.",
                    buttonTitle: isEnglish ? "Build mix" : "Mix oluştur",
                    action: refreshMix
                )
            } else {
                mixPlaceholder(
                    icon: "music.note.list",
                    message: isEnglish
                        ? "Your mix will appear after today's pick."
                        : "Mix'in günün önerisinden sonra burada görünecek.",
                    buttonTitle: isEnglish ? "Find today's track" : "Günün şarkısını bul",
                    action: fetchSuggestion
                )
            }
        }
    }

    private func mixPlaceholder(
        icon: String,
        message: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                AuraIconTile(systemName: icon, tint: .auraSky)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Color.auraInkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(buttonTitle, action: action)
                .buttonStyle(AuraSecondaryButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    // MARK: - Recently suggested

    /// Earlier suggestions, newest first, without today's pick or the mix.
    private var recentSongs: [SongSuggestion] {
        var seen = Set(viewModel.dailyMix.map(\.stableKey))
        if let today = viewModel.dailySuggestion {
            seen.insert(today.stableKey)
        }

        var songs: [SongSuggestion] = []
        for entry in historyManager.history where seen.insert(entry.song.stableKey).inserted {
            songs.append(entry.song)
            if songs.count == 10 { break }
        }
        return songs
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: isEnglish ? "History" : "Geçmiş",
                title: isEnglish ? "Recently suggested" : "Son önerilenler"
            ) {
                AuraSectionAction(
                    title: isEnglish ? "All" : "Tümü",
                    systemImage: "chevron.right",
                    iconTrailing: true
                ) {
                    router.openLibrary(.history)
                }
            }

            shelf {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(recentSongs) { song in
                        SongCard(song: song)
                    }
                }
                .padding(.vertical, 10)
            }
            .padding(.vertical, -10)
        }
    }

    // MARK: - Widget

    private var widgetSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                // In capitals: Turkish upper-casing would dot the I.
                eyebrow: "WIDGET",
                title: isEnglish ? "Today's pick, at a glance" : "Günün önerisi ana ekranında"
            )
            WidgetPromoCard(kind: .daily, isEnglish: isEnglish)
        }
    }

    // MARK: - Morning ritual

    private var ritualCard: some View {
        Button {
            AuraHaptics.select()
            router.selectedTab = .profile
        } label: {
            HStack(spacing: 14) {
                AuraIconTile(systemName: "alarm.fill", tint: .auraSun, size: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEnglish ? "Your morning ritual" : "Sabah ritüelin")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.auraInk)
                    Text(ritualSummary)
                        .font(.subheadline)
                        .foregroundStyle(Color.auraInkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.auraInkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .auraCard(padding: 16)
            .contentShape(RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous))
        }
        .buttonStyle(AuraPressStyle(scale: 0.985))
        .accessibilityElement(children: .combine)
        .accessibilityHint(isEnglish ? "Opens your profile" : "Profilini açar")
    }

    private var ritualSummary: String {
        let time = timeString(firebaseManager.userProfile?.wakeUpTime ?? Date())
        let platform = MusicPlatform(profileValue: firebaseManager.userProfile?.platform).name
        let genreCount = firebaseManager.userProfile?.genres.count ?? 0

        // No Turkish case suffix after the time: it would change with every minute.
        return isEnglish
            ? "Every day at \(time) · \(platform) · \(genreCount) \(genreCount == 1 ? "genre" : "genres")"
            : "Her gün \(time) · \(platform) · \(genreCount) tür"
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: languageManager.currentLanguage)
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    // MARK: - Actions

    private func refreshIfNeeded() {
        guard let profile = firebaseManager.userProfile else { return }
        viewModel.refreshIfNeeded(profile: profile)
    }

    private func fetchSuggestion() {
        guard let profile = firebaseManager.userProfile else { return }
        viewModel.refreshSuggestion(profile: profile)
    }

    private func refreshMix() {
        guard let profile = firebaseManager.userProfile else { return }
        viewModel.refreshMix(profile: profile)
    }
}
