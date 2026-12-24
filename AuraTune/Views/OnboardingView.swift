import SwiftUI
import UIKit

// MARK: - Steps

/// The pages of the first-run setup, in the order they are shown.
private enum OnboardingStep: Int, CaseIterable {
    case name
    case morning
    case taste
    case listening

    var palette: AuraPalette {
        switch self {
        case .name: return .sunrise
        case .morning: return .golden
        case .taste: return .orchid
        case .listening: return .ocean
        }
    }

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}

nonisolated private enum OnboardingSpace {
    static let name = "onboardingPage"
}

// MARK: - Screen

/// First-run profile setup as a short guided flow: name, wake-up time, genres,
/// then the listening service and song language.
struct OnboardingView: View {
    @StateObject private var viewModel = OnboardingViewModel()
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isNameFocused: Bool
    @State private var step: OnboardingStep = .name
    /// Which way the last step change went; the arriving page comes in from that side.
    @State private var movesForward = true
    @ScaledMetric(relativeTo: .subheadline) private var languageSwitchWidth: CGFloat = 108

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    private var isNameValid: Bool {
        !viewModel.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canComplete: Bool {
        !viewModel.selectedGenres.isEmpty && isNameValid && !viewModel.isSaving
    }

    /// Each step only asks for its own fields; the last one keeps the full check.
    private var canContinue: Bool {
        switch step {
        case .name: return isNameValid
        case .morning: return true
        case .taste: return !viewModel.selectedGenres.isEmpty
        case .listening: return canComplete
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.auraCanvas
                .ignoresSafeArea()

            AuraPageWash(palette: step.palette)
                .transition(.opacity)
                .id(step)

            page
        }
        .coordinateSpace(.named(OnboardingSpace.name))
        .safeAreaInset(edge: .top, spacing: 0) {
            topBar
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
    }

    /// Every step gets its own scroll view, so a new step always starts at the top.
    private var page: some View {
        ScrollView {
            stepContent
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AuraLayout.pagePadding)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .auraColumn()
                .overlay(alignment: .top) { OnboardingBarBackdrop() }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .auraScrollsToFocusedField()
        .transition(pageTransition)
        .id(step)
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case .name: nameStep
        case .morning: morningStep
        case .taste: tasteStep
        case .listening: listeningStep
        }
    }

    // MARK: - Motion

    private var stepAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(response: 0.38, dampingFraction: 0.86)
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }

        // A leaving page keeps the transition it was last drawn with, so it
        // cannot know which way the flow is about to move: it only fades, and
        // the arriving page carries the direction.
        let arriving = AnyTransition.offset(x: movesForward ? 36 : -36).combined(with: .opacity)
        let leaving = AnyTransition.opacity.animation(.easeOut(duration: 0.16))
        return .asymmetric(insertion: arriving, removal: leaving)
    }

    private var popTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity)
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            if let previous = step.previous {
                AuraIconButton(systemName: "chevron.left", label: isEnglish ? "Back" : "Geri") {
                    show(previous)
                }
                .disabled(viewModel.isSaving)
                .transition(popTransition)
            }

            OnboardingProgressBar(
                current: step.rawValue,
                total: OnboardingStep.allCases.count,
                label: isEnglish ? "Setup step" : "Kurulum adımı"
            )

            languageSwitch
        }
        .padding(.horizontal, AuraLayout.pagePadding)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .auraColumn()
        // Keeps taps on the bar from reaching what has scrolled beneath it.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    /// The app language, one tap away on every step. Read as a single switch by
    /// VoiceOver, which would otherwise spell out "TR" and "EN".
    private var languageSwitch: some View {
        AuraSegmentedControl(
            selection: $languageManager.currentLanguage,
            segments: [
                AuraSegment(value: "tr", title: "TR"),
                AuraSegment(value: "en", title: "EN")
            ]
        )
        .frame(width: min(languageSwitchWidth, 164))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEnglish ? "App language" : "Uygulama dili")
        .accessibilityValue(isEnglish ? "English" : "Türkçe")
        .accessibilityHint(isEnglish ? "Switches to Turkish" : "İngilizceye geçer")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            languageManager.currentLanguage = isEnglish ? "tr" : "en"
        }
    }

    // MARK: - Step: name

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            AuraBrandMark(size: 76)

            intro(
                eyebrow: isEnglish ? "Make it yours" : "Sana özel",
                title: isEnglish ? "Welcome to AuraTune" : "AuraTune'a hoş geldin",
                message: isEnglish
                    ? "A few choices shape every recommendation."
                    : "Birkaç seçim, tüm önerilerini sana göre şekillendirir."
            )

            VStack(alignment: .leading, spacing: 10) {
                AuraFieldLabel(text: isEnglish ? "Your name" : "Adın")
                nameField
            }
        }
    }

    private var nameField: some View {
        let prompt = isEnglish ? "e.g. Alex" : "Örn: Aysu"

        return HStack(spacing: 10) {
            Image(systemName: "person")
                .foregroundStyle(isNameFocused ? Color.auraAccent : Color.auraInkFaint)
                .frame(width: 20)
                .accessibilityHidden(true)

            TextField(
                prompt,
                text: $viewModel.userName,
                prompt: Text(prompt).foregroundStyle(Color.auraInkFaint)
            )
            .focused($isNameFocused)
            .textContentType(.name)
            .textInputAutocapitalization(.words)
            .submitLabel(.continue)
            .onSubmit(submitName)
            .accessibilityLabel(isEnglish ? "Your name" : "Adın")
        }
        .auraInput(isFocused: isNameFocused)
        // The whole field focuses, not only the text inside it.
        .contentShape(Rectangle())
        .onTapGesture { isNameFocused = true }
    }

    // MARK: - Step: morning

    private var morningStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            intro(
                eyebrow: isEnglish ? "Your rhythm" : "Senin ritmin",
                title: isEnglish ? "When does your day begin?" : "Günün kaçta başlıyor?",
                message: isEnglish
                    ? "Your daily song arrives every day at this time."
                    : "Günün şarkısı her gün bu saatte sana ulaşır."
            )

            DatePicker(
                isEnglish ? "Wake-up time" : "Uyanma saati",
                selection: $viewModel.wakeUpTime,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            // The wheel is always 320 pt wide and would stretch the page on narrow screens.
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
            .auraCard(padding: 12)

            changeLaterNote
        }
    }

    private var changeLaterNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "slider.horizontal.3")
                .accessibilityHidden(true)
            Text(isEnglish
                 ? "You can change all of this later in your profile."
                 : "Bunların hepsini sonra profilinden değiştirebilirsin.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Color.auraInkSoft)
    }

    // MARK: - Step: taste

    private var isGenreLimitReached: Bool {
        viewModel.selectedGenres.count >= Profile.maxGenreSelection
    }

    private var tasteStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            intro(
                eyebrow: isEnglish ? "Favorite genres" : "Sevdiğin türler",
                title: isEnglish ? "What moves you?" : "Neler dinlemeyi seversin?",
                message: isEnglish
                    ? "Your daily song and mix are chosen from these."
                    : "Günün şarkısı ve mix'in bu türlerden seçilir."
            )

            AuraFlowLayout(spacing: 8) {
                ForEach(viewModel.availableGenres, id: \.self) { (genre: String) in
                    genreChip(genre)
                }
            }
        }
    }

    private func genreChip(_ genre: String) -> some View {
        let isSelected = viewModel.selectedGenres.contains(genre)
        let isLocked = isGenreLimitReached && !isSelected

        // The plus is as wide as the checkmark that replaces it, so selecting
        // a chip never reflows the rows.
        return AuraChip(
            title: languageManager.localized(genre),
            systemImage: "plus",
            isSelected: isSelected
        ) {
            AuraHaptics.select()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                viewModel.toggleGenre(genre)
            }
        }
        .disabled(isLocked)
        .opacity(isLocked ? 0.4 : 1)
    }

    /// Stays above the button, so the count is in view however far the chips scroll.
    private var genreSummary: some View {
        let count = viewModel.selectedGenres.count
        let limit = Profile.maxGenreSelection
        let summary: String
        if isGenreLimitReached {
            summary = isEnglish
                ? "That's \(limit), the most you can pick. Remove one to add another."
                : "En fazla \(limit) tür seçebilirsin. Yenisini eklemek için önce birini kaldır."
        } else if count == 0 {
            summary = isEnglish
                ? "Pick at least one, up to \(limit)."
                : "En az bir, en fazla \(limit) tür seç."
        } else {
            summary = isEnglish
                ? "\(count) selected · up to \(limit)"
                : "\(count) tür seçildi · en fazla \(limit)"
        }

        return Text(summary)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.auraInkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.top, 4)
    }

    // MARK: - Step: listening

    private var listeningStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            intro(
                eyebrow: isEnglish ? "Last step" : "Son adım",
                title: isEnglish ? "Where do you listen?" : "Müziği nerede dinliyorsun?",
                message: isEnglish
                    ? "Songs open directly in this app."
                    : "Şarkılar doğrudan bu uygulamada açılır."
            )

            VStack(spacing: 12) {
                ForEach(viewModel.availablePlatforms, id: \.self) { (platform: String) in
                    platformRow(platform)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                AuraFieldLabel(text: isEnglish ? "Song language" : "Şarkı dili")
                AuraSegmentedControl(
                    selection: $viewModel.selectedSongLanguage,
                    segments: songLanguageSegments
                )
            }
        }
    }

    /// `value` is the string the profile stores; `MusicPlatform` only dresses it.
    private func platformRow(_ value: String) -> some View {
        let platform = MusicPlatform(profileValue: value)
        let isSelected = viewModel.selectedPlatform == value
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return Button {
            guard !isSelected else { return }
            AuraHaptics.select()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                viewModel.selectedPlatform = value
            }
        } label: {
            HStack(spacing: 14) {
                AuraIconTile(systemName: platform.icon, tint: platform.tint, size: 46)

                Text(platform.name)
                    .font(.headline)
                    .foregroundStyle(Color.auraInk)

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.auraAccent : Color.auraInk.opacity(0.2))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .auraCard(padding: 14, radius: 22)
            .overlay {
                shape.strokeBorder(isSelected ? Color.auraAccent : Color.clear, lineWidth: 2)
            }
            .contentShape(shape)
        }
        .buttonStyle(AuraPressStyle(scale: 0.985))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var songLanguageSegments: [AuraSegment<SongLanguagePreference>] {
        SongLanguagePreference.allCases.map { (option: SongLanguagePreference) -> AuraSegment<SongLanguagePreference> in
            AuraSegment(value: option, title: option.title(isEnglish: isEnglish))
        }
    }

    // MARK: - Shared pieces

    /// Ink rather than accent or soft grey: this text sits on the page wash,
    /// where tinted colours lose their contrast.
    private func intro(eyebrow: String, title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .auraEyebrow(Color.auraInk.opacity(0.72))
            Text(title)
                .font(.auraLargeTitle)
                .foregroundStyle(Color.auraInk)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.body)
                .foregroundStyle(Color.auraInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        AuraBottomBar {
            VStack(spacing: 10) {
                if step == .taste {
                    genreSummary
                        .transition(.opacity)
                }

                if step == .listening, let message = viewModel.errorMessage {
                    AuraBanner(kind: .error, message: message)
                        // Any larger, and it would cover the page on a small phone.
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .transition(.opacity)
                }

                primaryButton
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.errorMessage)
    }

    private var primaryButton: some View {
        Button(action: advance) {
            HStack(spacing: 8) {
                if step == .listening {
                    if viewModel.isSaving {
                        // Saving disables the button, so the spinner sits on the muted fill.
                        ProgressView()
                            .tint(Color.auraInkSoft)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(isEnglish ? "Complete setup" : "Kurulumu tamamla")
                } else {
                    Text(isEnglish ? "Continue" : "Devam")
                    Image(systemName: "arrow.right")
                }
            }
        }
        .buttonStyle(AuraPrimaryButtonStyle())
        .disabled(!canContinue)
    }

    // MARK: - Actions

    private func submitName() {
        guard isNameValid else { return }
        advance()
    }

    private func advance() {
        guard let next = step.next else {
            isNameFocused = false
            AuraHaptics.tap()
            Task { await viewModel.completeOnboarding() }
            return
        }
        AuraHaptics.select()
        show(next)
    }

    private func show(_ target: OnboardingStep) {
        isNameFocused = false
        movesForward = target.rawValue > step.rawValue
        withAnimation(stepAnimation) {
            step = target
        }
        // The page is replaced, so VoiceOver has to be told to start over.
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }
}

// MARK: - Pieces

/// One capsule per step, filled up to the current one.
private struct OnboardingProgressBar: View {
    let current: Int
    let total: Int
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? Color.auraAccent : Color.auraInk.opacity(0.14))
                    .frame(height: 5)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(current + 1) / \(total)")
    }
}

/// The frosted ground behind the top bar. It lives in the scrolling page, pins
/// itself under the bar and fades in once content starts to pass beneath it.
private struct OnboardingBarBackdrop: View {
    var body: some View {
        Color.clear
            .frame(height: 0)
            .background(alignment: .bottom) {
                Rectangle()
                    .fill(.regularMaterial)
                    // Tall enough to reach past the top bar and the status bar.
                    .frame(height: 400)
                    .overlay(alignment: .bottom) { AuraDivider() }
                    // Past the sides in landscape.
                    .padding(.horizontal, -120)
            }
            .visualEffect { content, proxy in
                let scrolled = -proxy.frame(in: .named(OnboardingSpace.name)).minY
                return content
                    .offset(y: max(scrolled, 0))
                    .opacity(min(max((scrolled - 4) / 20, 0), 1))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
