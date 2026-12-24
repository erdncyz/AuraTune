import SwiftUI

/// Choosing the name friends find each other by. A step every account goes through
/// once, and a sheet in the profile later.
struct UsernameView: View {
    /// Nil when it has to be answered before the app goes on.
    var onClose: (() -> Void)?

    @EnvironmentObject private var languageManager: LanguageManager
    @EnvironmentObject private var firebaseManager: FirebaseManager
    @ObservedObject private var social = SocialManager.shared
    @State private var username = ""
    @State private var error: SocialError?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var cleaned: String { SocialManager.normalized(username: username) }

    var body: some View {
        if let onClose {
            AuraSheet(
                title: isEnglish ? "Username" : "Kullanıcı adı",
                subtitle: explanation,
                closeLabel: isEnglish ? "Close" : "Kapat",
                onClose: onClose
            ) { form }
                .onAppear(perform: prepare)
        } else {
            AuraScreen(
                eyebrow: isEnglish ? "One last step" : "Son bir adım",
                title: isEnglish ? "Choose your username" : "Kullanıcı adını seç",
                subtitle: explanation,
                palette: .orchid
            ) {
                form
                Button(isEnglish ? "Log out" : "Çıkış yap") { try? firebaseManager.signOut() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.auraInkSoft)
                    .frame(maxWidth: .infinity, minHeight: AuraLayout.minTap)
            }
            .background(Color.auraCanvas.ignoresSafeArea())
            .onAppear(perform: prepare)
        }
    }

    private var explanation: String {
        isEnglish
            ? "Friends find you by it. Nobody sees your water or songs until you accept them."
            : "Arkadaşların seni bununla bulur. Sen kabul etmeden kimse suyunu ve şarkılarını göremez."
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                AuraFieldLabel(text: isEnglish ? "Username" : "Kullanıcı adı")
                HStack(spacing: 4) {
                    Text(verbatim: "@").foregroundStyle(Color.auraInkFaint)
                    TextField(isEnglish ? "username" : "kullanici_adi", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                        .keyboardType(.asciiCapable)
                        .submitLabel(.done)
                        .focused($isFocused)
                        .onSubmit(save)
                }
                .auraInput(isFocused: isFocused)
                Text(SocialError.usernameInvalid.message(isEnglish: isEnglish))
                    .font(.footnote)
                    .foregroundStyle(Color.auraInkFaint)
            }

            if let error {
                AuraBanner(kind: .error, message: error.message(isEnglish: isEnglish))
            }

            Button(action: save) {
                if isSaving { ProgressView().tint(.white) } else { Text(isEnglish ? "Continue" : "Devam et") }
            }
            .buttonStyle(AuraPrimaryButtonStyle())
            .disabled(isSaving || !SocialManager.isValid(username: cleaned))
        }
        .auraCard()
        .onChange(of: username) { _, _ in error = nil }
    }

    private func prepare() {
        guard username.isEmpty else { return }
        username = social.card?.username ?? Self.suggestion(from: firebaseManager.userProfile?.name ?? "")
    }

    /// "Erdinç Yılmaz" becomes "erdinc_yilmaz".
    private static func suggestion(from name: String) -> String {
        let plain = name.replacingOccurrences(of: "ı", with: "i").replacingOccurrences(of: "İ", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .lowercased(with: Locale(identifier: "en"))
            .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return String(plain.prefix(20))
    }

    private func save() {
        guard !isSaving, SocialManager.isValid(username: cleaned) else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await social.claim(username: cleaned)
                AuraHaptics.success()
                onClose?()
            } catch {
                self.error = SocialError(error)
                AuraHaptics.warning()
            }
        }
    }
}
