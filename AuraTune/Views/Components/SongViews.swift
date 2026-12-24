import SwiftUI
import UIKit

// MARK: - Platforms

/// How the streaming services look.
extension MusicPlatform {
    var icon: String {
        switch self {
        case .spotify: return "waveform.circle.fill"
        case .appleMusic: return "music.note"
        case .youtubeMusic: return "play.rectangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .spotify: return Color(light: 0x16843F, dark: 0x1ED760)
        case .appleMusic: return Color(light: 0xD9264A, dark: 0xFF4E6B)
        case .youtubeMusic: return Color(light: 0xD32020, dark: 0xFF5A52)
        }
    }

    func listenTitle(isEnglish: Bool) -> String {
        if isEnglish { return "Listen on \(name)" }
        switch self {
        case .spotify: return "Spotify'da dinle"
        case .appleMusic: return "Apple Music'te dinle"
        case .youtubeMusic: return "YouTube Music'te dinle"
        }
    }
}

// MARK: - Playback

enum SongPlayback {
    /// Opens the song in the listener's streaming app, or on the web when the
    /// app is not installed.
    @discardableResult
    static func open(_ song: SongSuggestion, on platform: MusicPlatform) async -> Bool {
        for place in await MusicPlaybackResolver.shared.destinations(for: song, on: platform) {
            let isOpen = await UIApplication.shared.open(
                place.url,
                options: place.needsApp ? [.universalLinksOnly: true] : [:]
            )
            if isOpen { return true }
        }
        return false
    }

    static func shareText(for song: SongSuggestion, isEnglish: Bool) -> String {
        isEnglish
            ? "\(song.title) — \(song.artist)\nA pick from AuraTune."
            : "\(song.title) — \(song.artist)\nAuraTune'dan bir öneri."
    }
}

// MARK: - Buttons

/// A round play button that opens the song in the listener's streaming app.
struct SongPlayButton: View {
    enum Style {
        /// Sunrise fill, for the canvas and cards.
        case accent
        /// White fill, for vivid aura backgrounds.
        case onAura
    }

    let song: SongSuggestion
    var size: CGFloat = 38
    var style: Style = .accent

    @EnvironmentObject private var firebaseManager: FirebaseManager
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var isOpening = false

    var body: some View {
        Button {
            guard !isOpening else { return }
            AuraHaptics.tap()
            isOpening = true
            Task {
                await SongPlayback.open(
                    song,
                    on: MusicPlatform(profileValue: firebaseManager.userProfile?.platform)
                )
                isOpening = false
            }
        } label: {
            ZStack {
                if style == .accent {
                    Circle().fill(.auraSunriseBright)
                } else {
                    Circle().fill(Color.white)
                }

                if isOpening {
                    ProgressView()
                        .controlSize(.small)
                        .tint(style == .accent ? .white : Color(rgb: 0x15141A))
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: size * 0.36, weight: .bold))
                        .foregroundStyle(style == .accent ? .white : Color(rgb: 0x15141A))
                        .offset(x: size * 0.03)
                }
            }
            .frame(width: size, height: size)
            .frame(width: max(size, AuraLayout.minTap), height: max(size, AuraLayout.minTap))
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.9))
        .accessibilityLabel(
            languageManager.currentLanguage == "en"
                ? "Play \(song.title)"
                : "\(song.title) parçasını çal"
        )
    }
}

/// A heart that adds the song to, or removes it from, the liked songs.
struct SongFavoriteButton: View {
    enum Style {
        /// Icon only, for rows.
        case plain
        /// Neutral circle, for cards.
        case soft
        /// Frosted circle, for vivid aura backgrounds.
        case onAura
    }

    let song: SongSuggestion
    var style: Style = .plain
    var size: CGFloat = AuraLayout.minTap

    @EnvironmentObject private var favoritesManager: FavoritesManager
    @EnvironmentObject private var languageManager: LanguageManager

    private static let liked = Color(light: 0xD9304A, dark: 0xFF6079)

    var body: some View {
        let isFavorite = favoritesManager.isFavorite(song)
        let isEnglish = languageManager.currentLanguage == "en"

        Button {
            if isFavorite { AuraHaptics.tap() } else { AuraHaptics.success() }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                favoritesManager.toggleFavorite(song)
            }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundStyle(foreground(isFavorite: isFavorite))
                .symbolEffect(.bounce, value: isFavorite)
                .frame(width: size, height: size)
                .background(background(isFavorite: isFavorite), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.88))
        .accessibilityLabel(
            isFavorite
                ? (isEnglish ? "Remove from favorites" : "Favorilerden çıkar")
                : (isEnglish ? "Add to favorites" : "Favorilere ekle")
        )
    }

    private func foreground(isFavorite: Bool) -> Color {
        switch style {
        case .onAura: return .white
        case .plain, .soft: return isFavorite ? Self.liked : .auraInkSoft
        }
    }

    private func background(isFavorite: Bool) -> Color {
        switch style {
        case .plain: return .clear
        case .soft: return .auraFill
        case .onAura: return Color.white.opacity(isFavorite ? 0.30 : 0.18)
        }
    }
}

// MARK: - Row

/// One song in a list: cover, title, artist, then like and play. Tapping the
/// row opens the song sheet.
struct SongRow<Accessory: View>: View {
    let song: SongSuggestion
    /// Position in a numbered list, starting at 1.
    var index: Int? = nil
    /// A third line, such as when and where the song was suggested.
    var caption: String? = nil
    var showsFavorite: Bool = true
    @ViewBuilder var accessory: () -> Accessory

    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var indexWidth: CGFloat = AuraLayout.songIndexWidth

    /// At accessibility sizes the words need the width: the number goes, and
    /// the buttons move below them.
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))

        layout {
            Button {
                router.show(song)
            } label: {
                HStack(spacing: 12) {
                    if let index, !isLargeText {
                        Text(String(format: "%02d", index))
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.auraInkFaint)
                            .lineLimit(1)
                            .frame(width: indexWidth, alignment: .leading)
                    }

                    ArtworkView(song: song, cornerRadius: 11)
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 2) {
                        // Song names are often long; a second line beats "Dünyanın So…".
                        Text(song.title)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(Color.auraInk)
                            .lineLimit(isLargeText ? nil : (caption == nil ? 2 : 1))
                        Text(song.artist)
                            .font(.subheadline)
                            .foregroundStyle(Color.auraInkSoft)
                            .lineLimit(isLargeText ? nil : 1)
                        if let caption {
                            Text(caption)
                                .font(.caption)
                                .foregroundStyle(Color.auraInkFaint)
                                .lineLimit(isLargeText ? nil : 1)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: isLargeText)

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(AuraPressStyle(scale: 0.985))
            .accessibilityLabel(accessibilityTitle)
            .accessibilityHint(
                languageManager.currentLanguage == "en" ? "Opens song details" : "Şarkı detayını açar"
            )

            HStack(spacing: 0) {
                if showsFavorite {
                    SongFavoriteButton(song: song)
                }
                SongPlayButton(song: song)
                accessory()
            }
        }
        .padding(.vertical, 8)
    }

    private var accessibilityTitle: String {
        var parts = [song.title, song.artist]
        if let caption { parts.append(caption) }
        return parts.joined(separator: ", ")
    }
}

extension SongRow where Accessory == EmptyView {
    init(
        song: SongSuggestion,
        index: Int? = nil,
        caption: String? = nil,
        showsFavorite: Bool = true
    ) {
        self.init(
            song: song,
            index: index,
            caption: caption,
            showsFavorite: showsFavorite,
            accessory: { EmptyView() }
        )
    }
}

/// The placeholder for a `SongRow` while a list loads.
struct SongRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            AuraSkeleton(width: 48, height: 48, radius: 11)
            VStack(alignment: .leading, spacing: 8) {
                AuraSkeleton(width: 150, height: 14)
                AuraSkeleton(width: 96, height: 12)
            }
            Spacer(minLength: 0)
            AuraSkeleton(width: 38, height: 38, radius: 19)
        }
        .padding(.vertical, 8)
        .auraShimmer()
    }
}

// MARK: - Card

/// A song as a cover with its title, for horizontal shelves.
struct SongCard: View {
    let song: SongSuggestion
    var width: CGFloat = 148

    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button {
            router.show(song)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ArtworkView(song: song, cornerRadius: 18)
                    .frame(width: width, height: width)
                    .shadow(
                        color: .black.opacity(colorScheme == .dark ? 0 : 0.10),
                        radius: 12,
                        y: 6
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.auraInk)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.footnote)
                        .foregroundStyle(Color.auraInkSoft)
                        .lineLimit(1)
                }
            }
            .frame(width: width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle())
        .accessibilityLabel("\(song.title), \(song.artist)")
        .accessibilityHint(
            languageManager.currentLanguage == "en" ? "Opens song details" : "Şarkı detayını açar"
        )
    }
}

// MARK: - Aura

/// A song's own light: colours from its artwork once that has loaded, and a
/// palette seeded from its name until then.
struct SongAura: View {
    let song: SongSuggestion
    var animated: Bool

    @State private var palette: AuraPalette

    init(song: SongSuggestion, animated: Bool = false) {
        self.song = song
        self.animated = animated
        _palette = State(initialValue: SongAura.knownPalette(for: song))
    }

    var body: some View {
        ZStack {
            AuraBackdrop(palette: palette, animated: animated)
                .id(palette)
                .transition(.opacity)

            AuraLegibilityScrim()
        }
        .task(id: song.stableKey) {
            let known = SongAura.knownPalette(for: song)
            if palette != known { palette = known }

            let resolved = await ArtworkService.shared.palette(for: song)
            guard !Task.isCancelled, resolved != palette else { return }
            withAnimation(.easeInOut(duration: 0.7)) {
                palette = resolved
            }
        }
        .accessibilityHidden(true)
    }

    private static func knownPalette(for song: SongSuggestion) -> AuraPalette {
        ArtworkService.shared.cachedPalette(for: song) ?? .seeded(song.stableKey)
    }
}

/// The frosted capsule label used on top of an aura.
struct AuraOnAuraBadge: View {
    let text: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.caption2.weight(.bold))
                .tracking(1.1)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(Color.black.opacity(0.24), in: Capsule())
        .overlay {
            Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
    }
}

// MARK: - Hero

/// The day's song, presented like a record in its sleeve on the song's aura.
struct SongHeroCard<TopAction: View>: View {
    let song: SongSuggestion
    let eyebrow: String
    var eyebrowIcon: String? = "sun.max.fill"
    @ViewBuilder var topAction: () -> TopAction

    @EnvironmentObject private var firebaseManager: FirebaseManager
    @EnvironmentObject private var languageManager: LanguageManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isOpening = false

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var platform: MusicPlatform { MusicPlatform(profileValue: firebaseManager.userProfile?.platform) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AuraOnAuraBadge(text: eyebrow, systemImage: eyebrowIcon)
                Spacer(minLength: 0)
                topAction()
            }

            sleeve
                .padding(.top, 20)

            VStack(alignment: .leading, spacing: 6) {
                Text(song.title)
                    .font(.auraTitle1)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)

                Text(song.artist)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 22)
            .accessibilityElement(children: .combine)

            if !song.message.isEmpty {
                Text(song.message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.90))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }

            // The heart moves below the button once large text needs the width.
            let actions = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))

            actions {
                Button {
                    listen()
                } label: {
                    HStack(spacing: 8) {
                        if isOpening {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color(rgb: 0x15141A))
                        } else {
                            Image(systemName: "play.fill")
                        }
                        // "YouTube Music'te dinle" is a little long for a small phone.
                        Text(platform.listenTitle(isEnglish: isEnglish))
                            .lineLimit(dynamicTypeSize <= .large ? 1 : nil)
                            .minimumScaleFactor(0.75)
                    }
                }
                .buttonStyle(AuraOnAuraButtonStyle())

                SongFavoriteButton(song: song, style: .onAura, size: AuraLayout.controlHeight)
            }
            .padding(.top, 20)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { SongAura(song: song, animated: true) }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 24, y: 14)
        .environment(\.colorScheme, .dark)
        .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .onTapGesture {
            router.show(song)
        }
        .accessibilityAction(named: isEnglish ? "Song details" : "Şarkı detayı") {
            router.show(song)
        }
    }

    private var sleeve: some View {
        let side: CGFloat = 164

        return ZStack(alignment: .leading) {
            AuraVinyl(label: Color(rgb: 0xF0683F), spinning: true)
                .frame(width: side * 0.94, height: side * 0.94)
                .offset(x: side * 0.48)

            ArtworkView(song: song, cornerRadius: 18, quality: .large)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.38), radius: 18, x: 4, y: 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func listen() {
        guard !isOpening else { return }
        AuraHaptics.tap()
        isOpening = true
        Task {
            await SongPlayback.open(song, on: platform)
            isOpening = false
        }
    }
}

extension SongHeroCard where TopAction == EmptyView {
    init(song: SongSuggestion, eyebrow: String, eyebrowIcon: String? = "sun.max.fill") {
        self.init(song: song, eyebrow: eyebrow, eyebrowIcon: eyebrowIcon, topAction: { EmptyView() })
    }
}

/// The placeholder for the hero while the day's song is being picked.
struct SongHeroSkeleton: View {
    let title: String
    let message: String
    var palette: AuraPalette = .sunrise

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AuraSkeleton(width: 132, height: 30, radius: 15, color: .white.opacity(0.16))

            AuraSkeleton(width: 164, height: 164, radius: 18, color: .white.opacity(0.16))
                .padding(.top, 20)

            VStack(alignment: .leading, spacing: 10) {
                AuraSkeleton(width: 220, height: 24, radius: 8, color: .white.opacity(0.18))
                AuraSkeleton(width: 140, height: 16, radius: 6, color: .white.opacity(0.14))
            }
            .padding(.top, 24)

            HStack(spacing: 10) {
                ProgressView()
                    .tint(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.top, 24)
            .accessibilityElement(children: .combine)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraShimmer()
        .background {
            ZStack {
                AuraBackdrop(palette: palette, animated: true)
                AuraLegibilityScrim()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Detail

/// Everything about one song: cover, why it was picked, and where to hear it.
/// White on the song's aura; place it over `SongAura` or another dark aura.
struct SongDetailContent<Extra: View>: View {
    let song: SongSuggestion
    /// A frosted label above the title, such as the mood the song was found for.
    var eyebrow: String? = nil
    var eyebrowIcon: String? = nil
    /// Extra actions shown right under the listen button.
    @ViewBuilder var extra: () -> Extra

    @EnvironmentObject private var firebaseManager: FirebaseManager
    @EnvironmentObject private var favoritesManager: FavoritesManager
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var metadata: SongRelease?
    @State private var openingPlatform: MusicPlatform?

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    /// Buttons sit side by side while their labels fit, and stack at
    /// accessibility text sizes.
    private var pairLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }
    private var platform: MusicPlatform { MusicPlatform(profileValue: firebaseManager.userProfile?.platform) }

    var body: some View {
        VStack(spacing: 0) {
            // Smaller on a phone held sideways, so the title stays in view.
            ArtworkView(song: song, cornerRadius: 26, quality: .large)
                .frame(maxWidth: verticalSizeClass == .compact ? 168 : 296)
                .shadow(color: .black.opacity(0.42), radius: 30, y: 18)
                .padding(.horizontal, 20)

            VStack(spacing: 8) {
                if let eyebrow {
                    AuraOnAuraBadge(text: eyebrow, systemImage: eyebrowIcon)
                        .padding(.bottom, 4)
                }

                Text(song.title)
                    .font(.auraTitle1)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(song.artist)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .multilineTextAlignment(.center)

                if !releaseDetails.isEmpty {
                    // On one line if it fits; otherwise the album gets its own.
                    ViewThatFits(in: .horizontal) {
                        Text(releaseDetails.joined(separator: "  ·  "))
                            .lineLimit(1)

                        VStack(spacing: 3) {
                            Text(releaseDetails[0])
                                .lineLimit(2)
                            if releaseDetails.count > 1 {
                                Text(releaseDetails.dropFirst().joined(separator: "  ·  "))
                                    .lineLimit(1)
                            }
                        }
                        .multilineTextAlignment(.center)
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.top, 2)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 28)

            if !song.message.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label(isEnglish ? "Why this song" : "Neden bu şarkı", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .tracking(1.1)
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.78))

                    Text(song.message)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.96))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                }
                .padding(.top, 24)
            }

            VStack(spacing: 12) {
                Button {
                    listen(on: platform)
                } label: {
                    HStack(spacing: 8) {
                        if openingPlatform == platform {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color(rgb: 0x15141A))
                        } else {
                            Image(systemName: "play.fill")
                        }
                        Text(platform.listenTitle(isEnglish: isEnglish))
                    }
                }
                .buttonStyle(AuraOnAuraButtonStyle())

                extra()

                pairLayout {
                    favoritePill
                    sharePill
                }
            }
            .padding(.top, 24)

            otherPlatforms
                .padding(.top, 26)
        }
        .task(id: song.stableKey) {
            metadata = ArtworkService.shared.cachedMetadata(for: song)
            let resolved = await ArtworkService.shared.metadata(for: song)
            guard !Task.isCancelled, resolved != metadata else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                metadata = resolved
            }
        }
    }

    /// Album, year and genre, as far as they are known.
    private var releaseDetails: [String] {
        guard let metadata else { return [] }
        return [metadata.album, metadata.year, metadata.genre.map(languageManager.localized)]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var favoritePill: some View {
        let isFavorite = favoritesManager.isFavorite(song)

        return Button {
            if isFavorite { AuraHaptics.tap() } else { AuraHaptics.success() }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                favoritesManager.toggleFavorite(song)
            }
        } label: {
            pillLabel(
                isFavorite ? (isEnglish ? "Liked" : "Beğenildi") : (isEnglish ? "Like" : "Beğen"),
                systemImage: isFavorite ? "heart.fill" : "heart",
                isOn: isFavorite
            )
        }
        .buttonStyle(AuraPressStyle(scale: 0.96))
        .accessibilityLabel(
            isFavorite
                ? (isEnglish ? "Remove from favorites" : "Favorilerden çıkar")
                : (isEnglish ? "Add to favorites" : "Favorilere ekle")
        )
    }

    private var sharePill: some View {
        ShareLink(item: SongPlayback.shareText(for: song, isEnglish: isEnglish)) {
            pillLabel(isEnglish ? "Share" : "Paylaş", systemImage: "square.and.arrow.up", isOn: false)
        }
        .buttonStyle(AuraPressStyle(scale: 0.96))
    }

    private func pillLabel(_ title: String, systemImage: String, isOn: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 48)
        // The edge marks the "on" state: a paler fill would cost the white
        // label its contrast.
        .background(Color.white.opacity(isOn ? 0.18 : 0.16), in: Capsule())
        .overlay {
            Capsule().strokeBorder(Color.white.opacity(isOn ? 0.5 : 0.16), lineWidth: 1)
        }
        .contentShape(Capsule())
    }

    private var otherPlatforms: some View {
        VStack(spacing: 12) {
            Text(isEnglish ? "Also on" : "Şurada da aç")
                .font(.caption.weight(.bold))
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.66))

            pairLayout {
                ForEach(MusicPlatform.allCases.filter { $0 != platform }) { other in
                    Button {
                        listen(on: other)
                    } label: {
                        HStack(spacing: 6) {
                            if openingPlatform == other {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                            } else {
                                Image(systemName: other.icon)
                            }
                            Text(other.name)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 14)
                        .frame(minHeight: AuraLayout.minTap)
                        .background(Color.black.opacity(0.22), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(AuraPressStyle(scale: 0.95))
                    .accessibilityLabel(other.listenTitle(isEnglish: isEnglish))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func listen(on target: MusicPlatform) {
        guard openingPlatform == nil else { return }
        AuraHaptics.tap()
        openingPlatform = target
        Task {
            await SongPlayback.open(song, on: target)
            openingPlatform = nil
        }
    }
}

extension SongDetailContent where Extra == EmptyView {
    init(song: SongSuggestion, eyebrow: String? = nil, eyebrowIcon: String? = nil) {
        self.init(song: song, eyebrow: eyebrow, eyebrowIcon: eyebrowIcon, extra: { EmptyView() })
    }
}

/// The song sheet any tab can open through `AppRouter.show(_:)`.
struct SongDetailSheet: View {
    let song: SongSuggestion

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager

    var body: some View {
        ZStack(alignment: .topTrailing) {
            SongAura(song: song, animated: true)
                .ignoresSafeArea()

            ScrollView {
                SongDetailContent(song: song)
                    .padding(.horizontal, 24)
                    .padding(.top, 64)
                    .padding(.bottom, 32)
                    .auraColumn(maxWidth: 520)
            }
            .scrollIndicators(.hidden)

            AuraIconButton(
                systemName: "xmark",
                label: languageManager.currentLanguage == "en" ? "Close" : "Kapat",
                style: .onAura
            ) {
                dismiss()
            }
            .padding(.top, 14)
            .padding(.trailing, 16)
        }
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }
}
