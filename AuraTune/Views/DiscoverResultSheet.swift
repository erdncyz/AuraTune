import SwiftUI
import UIKit

/// Where a mood search plays out. The sheet opens the moment the search
/// starts: it waits on the mood's aura, then turns into the song that was
/// found, or says what went wrong.
struct DiscoverResultSheet: View {
    @ObservedObject var viewModel: DiscoverViewModel
    /// The mood the search runs for.
    let mood: Mood
    /// Runs the search again for the same mood.
    let onSearchAgain: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var languageManager: LanguageManager

    private static let stateAnimation = Animation.easeInOut(duration: 0.45)

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            backdrop
                .ignoresSafeArea()

            content

            AuraIconButton(
                systemName: "xmark",
                label: isEnglish ? "Close" : "Kapat",
                style: .onAura
            ) {
                dismiss()
            }
            .padding(.top, 14)
            .padding(.trailing, 16)
        }
        .animation(Self.stateAnimation, value: viewModel.suggestion)
        .animation(Self.stateAnimation, value: viewModel.errorMessage)
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .onChange(of: viewModel.suggestion) { _, song in
            guard let song else { return }
            AuraHaptics.success()
            announce(isEnglish
                     ? "Song found: \(song.title), \(song.artist)"
                     : "Şarkın bulundu: \(song.title), \(song.artist)")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            guard let message else { return }
            AuraHaptics.warning()
            announce(message)
        }
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        ZStack {
            // Opaque, so the cross-fade between the two auras never lets the
            // sheet's own background through.
            mood.palette.base

            if let song = viewModel.suggestion {
                SongAura(song: song, animated: true)
                    .transition(.opacity)
            } else {
                moodAura
                    .transition(.opacity)
            }
        }
    }

    private var moodAura: some View {
        ZStack {
            AuraBackdrop(palette: mood.palette, animated: true)
            AuraLegibilityScrim()
        }
    }

    // MARK: - States

    @ViewBuilder private var content: some View {
        if let song = viewModel.suggestion {
            found(song)
                .transition(.scale(scale: 0.97).combined(with: .opacity))
        } else if let message = viewModel.errorMessage {
            centered { failed(message) }
                .transition(.opacity)
        } else {
            centered { searching }
                .transition(.opacity)
        }
    }

    /// Centres a short panel, and lets it scroll once large text makes it
    /// taller than the sheet.
    private func centered<Panel: View>(@ViewBuilder _ panel: () -> Panel) -> some View {
        let padded = panel()
            .padding(.horizontal, 32)
            .padding(.vertical, 64)
            .auraColumn(maxWidth: 520)

        return ViewThatFits(in: .vertical) {
            padded
                .frame(maxHeight: .infinity)

            ScrollView {
                padded
            }
            .scrollIndicators(.hidden)
        }
    }

    private func headline(title: String, message: String) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.auraTitle1)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(message)
                .font(.body)
                .foregroundStyle(.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Searching

    private var searching: some View {
        VStack(spacing: 0) {
            DiscoverSheetBadge(symbol: mood.symbol, isPulsing: true)

            headline(
                title: isEnglish ? "Finding your song" : "Şarkın aranıyor",
                message: searchingMessage
            )
            .padding(.top, 20)

            if reduceMotion {
                // The badge stands still, so a spinner shows the search is alive.
                ProgressView()
                    .tint(.white)
                    .padding(.top, 24)
            }
        }
    }

    /// The Turkish line takes the mood's name as it is, with no case suffix.
    private var searchingMessage: String {
        isEnglish
            ? "Picking a song for your \(mood.name(isEnglish: true).lowercased()) mood."
            : "\(mood.name(isEnglish: false)) ruh haline uygun bir şarkı seçiyoruz."
    }

    // MARK: - Found

    private func found(_ song: SongSuggestion) -> some View {
        // The mood the song was found for, which is the sheet's own in practice.
        let foundMood = viewModel.suggestionMood ?? mood

        return ScrollView {
            SongDetailContent(
                song: song,
                eyebrow: foundMood.name(isEnglish: isEnglish),
                eyebrowIcon: foundMood.symbol
            ) {
                anotherSongButton
            }
            .padding(.horizontal, 24)
            .padding(.top, 64)
            .padding(.bottom, 32)
            .auraColumn(maxWidth: 520)
        }
        .scrollIndicators(.hidden)
    }

    private var anotherSongButton: some View {
        Button {
            AuraHaptics.tap()
            onSearchAgain()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text(isEnglish ? "Another song" : "Başka bir şarkı")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color.white.opacity(0.16), in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(AuraPressStyle(scale: 0.96))
    }

    // MARK: - Failed

    private func failed(_ message: String) -> some View {
        VStack(spacing: 0) {
            DiscoverSheetBadge(symbol: "exclamationmark.triangle.fill")

            headline(
                title: isEnglish ? "Not this time" : "Bu sefer olmadı",
                message: message
            )
            .padding(.top, 20)

            Button {
                AuraHaptics.tap()
                onSearchAgain()
            } label: {
                Label(isEnglish ? "Try again" : "Tekrar dene", systemImage: "arrow.clockwise")
            }
            .buttonStyle(AuraOnAuraButtonStyle())
            .padding(.top, 28)

            Button {
                dismiss()
            } label: {
                Text(isEnglish ? "Close" : "Kapat")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.84))
                    .frame(maxWidth: .infinity, minHeight: AuraLayout.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AuraPressStyle(scale: 0.96))
            .padding(.top, 8)
        }
    }

    // MARK: - Accessibility

    /// The sheet changes state on its own, so VoiceOver is told the outcome.
    /// It waits for the cross-fade: spoken any earlier, the cursor moving to
    /// the new content would cut it off.
    private func announce(_ text: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            UIAccessibility.post(notification: .announcement, argument: text)
        }
    }
}

// MARK: - Badge

/// A symbol in a frosted circle. While `isPulsing` it breathes, which is how
/// the sheet shows that the search is still running.
private struct DiscoverSheetBadge: View {
    let symbol: String
    var isPulsing: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    private let size: CGFloat = 116

    var body: some View {
        ZStack {
            if isPulsing {
                Circle()
                    .fill(Color.white.opacity(0.12))
                    .scaleEffect(isExpanded ? 1.3 : 1)
                    .opacity(isExpanded ? 0 : 1)
            }

            Circle()
                .fill(Color.white.opacity(0.18))
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.26), lineWidth: 1)
                }
                .scaleEffect(isExpanded ? 1.04 : 1)

            Image(systemName: symbol)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        // Room for the halo, so it never touches the text below.
        .padding(size * 0.15)
        .onAppear(perform: startPulsing)
        .accessibilityHidden(true)
    }

    private func startPulsing() {
        guard isPulsing, !reduceMotion else { return }
        // From rest each time, as `AuraBackdrop` does: a view that comes back
        // keeps its old end state, which would leave the loop stopped.
        isExpanded = false
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                isExpanded = true
            }
        }
    }
}
