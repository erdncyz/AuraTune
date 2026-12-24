import SwiftUI

/// Choosing the emoji that stands for the listener on friends' screens.
struct AvatarPickerView: View {
    @EnvironmentObject private var languageManager: LanguageManager
    @ObservedObject private var social = SocialManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var saving: String?
    @State private var error: SocialError?

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    var body: some View {
        AuraSheet(
            title: isEnglish ? "Profile picture" : "Profil resmi",
            subtitle: isEnglish ? "Your friends see it next to your name." : "Arkadaşların bunu adının yanında görür.",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            if let card = social.card {
                VStack(spacing: 12) {
                    PersonAvatar(person: card, size: 112)
                    if card.emoji != nil {
                        Button(isEnglish ? "Use my initials" : "Baş harflerimi kullan") { choose(nil) }
                            .buttonStyle(SocialPillStyle(isQuiet: true))
                            .disabled(saving != nil)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            if let error { AuraBanner(kind: .error, message: error.message(isEnglish: isEnglish)) }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 10)], spacing: 10) {
                ForEach(SocialEmoji.all, id: \.self) { emoji in
                    let isSelected = (saving ?? social.card?.emoji) == emoji
                    Button { choose(emoji) } label: {
                        Text(emoji)
                            .font(.system(size: 31))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(isSelected ? Color.auraAccentSoft : Color.auraFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.auraAccent, lineWidth: 2)
                                }
                            }
                    }
                    .buttonStyle(AuraPressStyle(scale: 0.9))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .disabled(saving != nil || social.card == nil)
            .auraCard(padding: 14)
        }
    }

    private func choose(_ emoji: String?) {
        guard saving == nil else { return }
        AuraHaptics.select()
        saving = emoji ?? ""
        Task {
            defer { saving = nil }
            do {
                try await social.choose(emoji: emoji)
                error = nil
            } catch {
                self.error = SocialError(error)
            }
        }
    }
}
