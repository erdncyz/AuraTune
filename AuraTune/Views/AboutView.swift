import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageManager: LanguageManager

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    private var versionLine: String {
        "v\(appVersion) · \(isEnglish ? "Build" : "Derleme") \(buildNumber)"
    }

    var body: some View {
        AuraSheet(
            title: isEnglish ? "About" : "Hakkında",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            brandHero
            storyCard
            featuresSection
            credits
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }

    // MARK: - Brand

    private var brandHero: some View {
        VStack(spacing: 0) {
            AuraBrandMark(size: 88)

            Text(verbatim: "AuraTune")
                .font(.auraLargeTitle)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 20)

            Text(versionLine)
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.84))
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.vertical, 34)
        .background {
            ZStack {
                AuraBackdrop(palette: .sunrise, animated: true)
                AuraLegibilityScrim()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 24, y: 14)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Story

    private var storyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraIconTile(systemName: "sparkles", tint: .auraAccent, size: 44)

            VStack(alignment: .leading, spacing: 8) {
                Text(isEnglish ? "Music that meets the moment" : "Anına eşlik eden müzik")
                    .font(.auraTitle3)
                    .foregroundStyle(Color.auraInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text(isEnglish
                    ? "AuraTune pairs your preferences, daily rhythm and current mood with a song worth hearing. Your daily pick and every discovery stay close in one personal library."
                    : "AuraTune; tercihlerini, günlük ritmini ve o anki ruh halini dinlemeye değer bir şarkıyla buluşturur. Günlük önerin ve tüm keşiflerin kişisel kütüphanende bir arada kalır.")
                    .font(.body)
                    .foregroundStyle(Color.auraInkSoft)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    // MARK: - Features

    private var featuresSection: some View {
        let items = features

        return VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(title: isEnglish ? "What's inside" : "AuraTune'da neler var?")

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, feature in
                    AuraSettingRow(
                        systemImage: feature.icon,
                        tint: feature.tint,
                        title: feature.title,
                        subtitle: feature.description
                    )
                    .accessibilityElement(children: .combine)

                    if index < items.count - 1 {
                        AuraDivider(leading: 52)
                            .padding(.vertical, 12)
                    }
                }
            }
            .auraCard()
        }
    }

    private var features: [AboutFeature] {
        [
            AboutFeature(
                icon: "sunrise.fill",
                tint: .auraSun,
                title: isEnglish ? "Daily pick" : "Günlük öneri",
                description: isEnglish
                    ? "A fresh recommendation shaped by your profile"
                    : "Profiline göre şekillenen yeni bir şarkı"
            ),
            AboutFeature(
                icon: "face.smiling",
                tint: .auraSky,
                title: isEnglish ? "Mood discovery" : "Ruh hali keşfi",
                description: isEnglish
                    ? "Music matched to how you feel right now"
                    : "O an nasıl hissettiğine uygun müzik"
            ),
            AboutFeature(
                icon: "bell.badge.fill",
                tint: .auraWater,
                title: isEnglish ? "Personal reminders" : "Kişisel hatırlatıcılar",
                description: isEnglish
                    ? "Hydration, medicine and morning notifications"
                    : "Su, ilaç ve sabah bildirimleri"
            ),
            AboutFeature(
                icon: "heart.text.square.fill",
                tint: .auraAccent,
                title: isEnglish ? "One library" : "Tek kütüphane",
                description: isEnglish
                    ? "Liked songs and recommendation history together"
                    : "Beğeniler ve öneri geçmişi bir arada"
            )
        ]
    }

    // MARK: - Credits

    private var credits: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Text(isEnglish ? "Made with care by" : "Özenle geliştiren")
                Image(systemName: "heart.fill")
                    .foregroundStyle(Color.auraAccent)
                    .accessibilityHidden(true)
                Text(verbatim: "Erdinç Yılmaz")
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.auraInkSoft)

            Text(verbatim: "© 2026 AuraTune")
                .font(.caption)
                .foregroundStyle(Color.auraInkFaint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct AboutFeature: Identifiable {
    let icon: String
    let tint: Color
    let title: String
    let description: String

    var id: String { icon }
}

#Preview {
    AboutView()
        .environmentObject(LanguageManager.shared)
}
