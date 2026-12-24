import SwiftUI
import UIKit

// MARK: - Scroll space

nonisolated private enum AuthScreenSpace {
    static let name = "authScreen"
}

// MARK: - Screen

/// Sign in and registration: the brand on its sunrise aura, and the form on a
/// sheet of canvas that runs to the bottom edge of the screen.
struct AuthView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var viewModel = AuthViewModel()
    @FocusState private var focusedField: Field?
    @State private var showsPassword = false
    @State private var showsConfirmation = false
    @State private var hasAppeared = false
    @Namespace private var languageThumb

    private enum Field: Hashable {
        case name
        case email
        case password
        case confirmation
    }

    private static let gutter: CGFloat = 24
    private static let formSpring = Animation.spring(response: 0.34, dampingFraction: 0.84)

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var isRegistering: Bool { viewModel.mode == .register }

    var body: some View {
        ZStack {
            backdrop

            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        hero(breathing: heroBreathing(in: proxy))
                            .opacity(hasAppeared ? 1 : 0)

                        panel
                            .offset(y: hasAppeared || reduceMotion ? 0 : 36)
                            .opacity(hasAppeared ? 1 : 0)
                    }
                    .animation(Self.formSpring, value: viewModel.mode)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .auraScrollsToFocusedField()
            }
        }
        .coordinateSpace(.named(AuthScreenSpace.name))
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                hasAppeared = true
            }
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            guard let message else { return }
            AuraHaptics.warning()
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        .onChange(of: viewModel.infoMessage) { _, message in
            guard let message else { return }
            AuraHaptics.success()
            UIAccessibility.post(notification: .announcement, argument: message)
        }
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        ZStack {
            AuraBackdrop(palette: .sunrise, animated: true)
            AuraLegibilityScrim()
        }
        .ignoresSafeArea()
    }

    /// Extra air around the brand on tall screens, and none on the smallest
    /// phones or for the longer register form, where the main action has to
    /// stay above the fold. Size plus insets is the whole screen, so the
    /// keyboard does not move anything.
    private func heroBreathing(in proxy: GeometryProxy) -> CGFloat {
        guard !isRegistering else { return 0 }
        let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
        return min(max(screenHeight - 667, 0), 300) * 0.3
    }

    // MARK: - Hero

    private func hero(breathing: CGFloat) -> some View {
        VStack(spacing: 0) {
            languageControl
                .authDissolvesUnderStatusBar()
                .frame(maxWidth: .infinity, alignment: .trailing)

            brandBlock
                .padding(.top, 6 + breathing / 2)
        }
        .padding(.horizontal, Self.gutter)
        .padding(.top, 2)
        .padding(.bottom, 22 + breathing / 2)
        .auraColumn()
        .environment(\.colorScheme, .dark)
    }

    /// The language picker as a small frosted switch. The pill is drawn 8 pt
    /// shorter than its 44 pt touch targets. Only the thumb animates; the rest
    /// of the screen changes language at once.
    private var languageControl: some View {
        HStack(spacing: 2) {
            Image(systemName: "globe")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 26)
                .padding(.leading, 4)
                .accessibilityHidden(true)

            languageOption(code: "tr", title: "TR", name: "Türkçe")
            languageOption(code: "en", title: "EN", name: "English")
        }
        .padding(.horizontal, 4)
        .background {
            Capsule()
                .fill(Color.white.opacity(0.18))
                .overlay {
                    Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                }
                .padding(.vertical, 4)
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: languageManager.currentLanguage)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isEnglish ? "Language" : "Dil")
    }

    private func languageOption(code: String, title: String, name: String) -> some View {
        let isSelected = languageManager.currentLanguage == code

        return Button {
            guard !isSelected else { return }
            AuraHaptics.select()
            languageManager.currentLanguage = code
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(isSelected ? Color(rgb: 0x15141A) : Color.white)
                .padding(.horizontal, 10)
                .frame(minWidth: AuraLayout.minTap, minHeight: 28)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.white)
                            .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                            .matchedGeometryEffect(id: "thumb", in: languageThumb)
                    }
                }
                .frame(minHeight: AuraLayout.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var brandBlock: some View {
        VStack(spacing: 14) {
            AuraBrandMark(size: isRegistering ? 56 : 76)
                .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.9)
                .authDissolvesUnderStatusBar()

            VStack(spacing: 6) {
                Text(languageManager.localized(isRegistering ? "auth.welcomeNew" : "auth.welcomeBack"))
                    .auraEyebrow(Color.white.opacity(0.82))
                    .contentTransition(.opacity)
                    .authDissolvesUnderStatusBar()

                Text(verbatim: "AuraTune")
                    .font(.auraLargeTitle)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .authDissolvesUnderStatusBar()

                Text(languageManager.localized(isRegistering ? "auth.subtitle.register" : "auth.subtitle"))
                    .contentTransition(.opacity)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .authDissolvesUnderStatusBar()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 20) {
            modeControl
            fields

            if let message = viewModel.errorMessage {
                AuraBanner(kind: .error, message: message)
                    .transition(formTransition)
            }

            if let message = viewModel.infoMessage {
                AuraBanner(kind: .success, message: message)
                    .transition(formTransition)
            }

            submitButton
                .padding(.top, 4)
        }
        .animation(Self.formSpring, value: viewModel.mode)
        .animation(Self.formSpring, value: viewModel.errorMessage)
        .animation(Self.formSpring, value: viewModel.infoMessage)
        .animation(Self.formSpring, value: passwordNote)
        .animation(Self.formSpring, value: confirmationNote)
        .padding(.horizontal, Self.gutter)
        .padding(.top, 22)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background { panelSurface }
        .auraColumn()
        .overlay(alignment: .top) { statusBarVeil }
    }

    /// The canvas runs far past the form, so it still reaches the bottom edge
    /// on tall screens and while the page bounces.
    private var panelSurface: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)

        return shape
            .fill(Color.auraCanvas)
            .overlay { shape.strokeBorder(Color.auraHairline, lineWidth: 1) }
            .padding(.bottom, -1000)
            .shadow(color: .black.opacity(0.16), radius: 24, y: -6)
    }

    /// Frosts the status bar once the form has scrolled beneath it. It sits on
    /// the sheet's top edge and pins itself by geometry alone, like the compact
    /// bar of a tab.
    private var statusBarVeil: some View {
        AuraDivider()
            .background(alignment: .bottom) {
                // Tall enough to reach past the status bar on every device.
                Rectangle()
                    .fill(.regularMaterial)
                    .frame(height: 400)
            }
            .visualEffect { content, proxy in
                let passed = -proxy.frame(in: .named(AuthScreenSpace.name)).minY
                return content
                    .offset(y: max(passed, 0))
                    .opacity(Double(min(max(passed / 24, 0), 1)))
            }
            .allowsHitTesting(false)
    }

    private var modeControl: some View {
        AuraSegmentedControl(
            selection: modeSelection,
            segments: [
                AuraSegment(
                    value: AuthViewModel.Mode.login,
                    title: languageManager.localized("auth.mode.login"),
                    systemImage: "lock.open.fill"
                ),
                AuraSegment(
                    value: AuthViewModel.Mode.register,
                    title: languageManager.localized("auth.mode.register"),
                    systemImage: "person.badge.plus"
                )
            ]
        )
    }

    private var modeSelection: Binding<AuthViewModel.Mode> {
        Binding(
            get: { viewModel.mode },
            set: { mode in selectMode(mode) }
        )
    }

    /// Fields and messages arrive with a fade and a short drop.
    private var formTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -10))
    }

    // MARK: - Fields

    /// These say why the account cannot be created yet. Each waits until its
    /// field has been typed to the end, so it never complains mid-word.
    private var passwordNote: String? {
        let password = viewModel.password
        guard isRegistering, !password.isEmpty, password.count < 6, focusedField != .password else { return nil }
        return isEnglish ? "Use at least 6 characters." : "Şifren en az 6 karakter olmalı."
    }

    private var confirmationNote: String? {
        let password = viewModel.password
        let confirmation = viewModel.confirmPassword
        let isTyped = focusedField != .confirmation || confirmation.count >= password.count
        guard isRegistering, !confirmation.isEmpty, confirmation != password, isTyped else { return nil }
        return isEnglish ? "The passwords do not match." : "Şifreler aynı değil."
    }

    private var fields: some View {
        VStack(alignment: .trailing, spacing: 0) {
            VStack(spacing: 14) {
                if viewModel.mode == .register {
                    plainField(
                        .name,
                        title: languageManager.localized("auth.field.name"),
                        placeholder: languageManager.localized("auth.placeholder.name"),
                        icon: "person",
                        text: $viewModel.displayName,
                        contentType: .name,
                        keyboardType: .default
                    )
                    .transition(formTransition)
                }

                plainField(
                    .email,
                    title: languageManager.localized("auth.field.email"),
                    placeholder: languageManager.localized("auth.placeholder.email"),
                    icon: "envelope",
                    text: $viewModel.email,
                    contentType: .emailAddress,
                    keyboardType: .emailAddress
                )

                passwordField(
                    .password,
                    title: languageManager.localized("auth.field.password"),
                    placeholder: languageManager.localized(
                        isRegistering ? "auth.placeholder.password" : "auth.placeholder.currentPassword"
                    ),
                    text: $viewModel.password,
                    isVisible: $showsPassword,
                    note: passwordNote
                )

                if viewModel.mode == .register {
                    passwordField(
                        .confirmation,
                        title: languageManager.localized("auth.field.confirmPassword"),
                        placeholder: languageManager.localized("auth.placeholder.confirmPassword"),
                        text: $viewModel.confirmPassword,
                        isVisible: $showsConfirmation,
                        note: confirmationNote
                    )
                    .transition(formTransition)
                }
            }

            if viewModel.mode == .login {
                forgotPasswordButton
                    .transition(formTransition)
            }
        }
    }

    private func plainField(
        _ field: Field,
        title: String,
        placeholder: String,
        icon: String,
        text: Binding<String>,
        contentType: UITextContentType,
        keyboardType: UIKeyboardType
    ) -> some View {
        fieldRow(field, title: title, icon: icon) {
            TextField(placeholder, text: text, prompt: prompt(placeholder))
                .focused($focusedField, equals: field)
                .textContentType(contentType)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(field == .name ? .words : .never)
                .autocorrectionDisabled(true)
                .submitLabel(.next)
                .onSubmit { advanceFocus(after: field) }
                .accessibilityLabel(title)
        }
    }

    private func passwordField(
        _ field: Field,
        title: String,
        placeholder: String,
        text: Binding<String>,
        isVisible: Binding<Bool>,
        note: String?
    ) -> some View {
        fieldRow(field, title: title, icon: "lock", note: note) {
            Group {
                if isVisible.wrappedValue {
                    TextField(placeholder, text: text, prompt: prompt(placeholder))
                } else {
                    SecureField(placeholder, text: text, prompt: prompt(placeholder))
                }
            }
            .focused($focusedField, equals: field)
            .textContentType(viewModel.mode == .register ? .newPassword : .password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .submitLabel(field == .confirmation || viewModel.mode == .login ? .done : .next)
            .onSubmit { advanceFocus(after: field) }
            .accessibilityLabel(title)

            AuraIconButton(
                systemName: isVisible.wrappedValue ? "eye.slash" : "eye",
                label: isVisible.wrappedValue
                    ? (isEnglish ? "Hide password" : "Şifreyi gizle")
                    : (isEnglish ? "Show password" : "Şifreyi göster"),
                style: .plain,
                tint: Color.auraInkSoft
            ) {
                isVisible.wrappedValue.toggle()
            }
            .padding(.trailing, -10)
        }
    }

    /// The system's own placeholder grey is too faint on the field's fill.
    private func prompt(_ placeholder: String) -> Text {
        Text(placeholder).foregroundStyle(Color.auraInkFaint)
    }

    /// A caption over one input row: icon, field and anything that trails it.
    /// The whole row focuses the field, not just its line of text.
    private func fieldRow<Input: View>(
        _ field: Field,
        title: String,
        icon: String,
        note: String? = nil,
        @ViewBuilder input: () -> Input
    ) -> some View {
        let isFocused = focusedField == field

        return VStack(alignment: .leading, spacing: 8) {
            AuraFieldLabel(text: title)
                .padding(.leading, 4)
                .accessibilityHidden(true)

            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isFocused ? Color.auraAccent : Color.auraInkSoft)
                    .frame(minWidth: 24)
                    .accessibilityHidden(true)

                input()
            }
            .auraInput(isFocused: isFocused)
            .contentShape(Rectangle())
            .onTapGesture { focusedField = field }

            if let note {
                Label(note, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.auraNegative)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 4)
                    .transition(formTransition)
            }
        }
    }

    private var forgotPasswordButton: some View {
        Button {
            focusedField = nil
            Task { await viewModel.sendPasswordReset() }
        } label: {
            Text(LocalizedStringKey("auth.forgotPassword"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.auraAccentText)
                .frame(minHeight: AuraLayout.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.96))
        .disabled(viewModel.isLoading)
        .padding(.bottom, -10)
    }

    // MARK: - Main action

    private var submitButton: some View {
        Button {
            focusedField = nil
            Task { await viewModel.submit() }
        } label: {
            HStack(spacing: 9) {
                if viewModel.mode == .register {
                    submitAccessory
                }

                Text(viewModel.mode == .login
                    ? languageManager.localized("auth.submit.login")
                    : languageManager.localized("auth.submit.register"))

                if viewModel.mode == .login {
                    submitAccessory
                }
            }
        }
        .buttonStyle(AuraPrimaryButtonStyle())
        .disabled(!viewModel.canSubmit || viewModel.isLoading)
        .animation(.easeOut(duration: 0.2), value: viewModel.canSubmit)
        .animation(.easeOut(duration: 0.2), value: viewModel.isLoading)
    }

    /// The button is disabled while it is busy, so the spinner wears the
    /// disabled label colour rather than white.
    @ViewBuilder private var submitAccessory: some View {
        if viewModel.isLoading {
            ProgressView()
                .tint(Color.auraInkSoft)
        } else {
            Image(systemName: viewModel.mode == .login ? "arrow.right" : "person.crop.circle.badge.plus")
        }
    }

    // MARK: - Actions

    /// Switching modes also drops the keyboard and any message on screen.
    private func selectMode(_ mode: AuthViewModel.Mode) {
        focusedField = nil
        viewModel.mode = mode
        viewModel.clearMessages()
    }

    private func advanceFocus(after field: Field) {
        switch field {
        case .name:
            focusedField = .email
        case .email:
            focusedField = .password
        case .password where viewModel.mode == .register:
            focusedField = .confirmation
        case .password, .confirmation:
            focusedField = nil
            if viewModel.canSubmit {
                Task { await viewModel.submit() }
            }
        }
    }
}

// MARK: - Scroll effects

private extension View {
    /// Fades a piece of the brand out as it slides beneath the status bar, so
    /// it never collides with the clock while the keyboard pushes the page up.
    func authDissolvesUnderStatusBar() -> some View {
        visualEffect { content, proxy in
            let frame = proxy.frame(in: .named(AuthScreenSpace.name))
            let distance = max(frame.height * 0.6, 24)
            return content.opacity(Double(min(max(1 + frame.minY / distance, 0), 1)))
        }
    }
}

#Preview {
    AuthView()
        .environmentObject(LanguageManager.shared)
}
