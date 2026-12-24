import SwiftUI

struct NotificationsView: View {
    @EnvironmentObject var languageManager: LanguageManager

    private let notifications: [AppNotification] = [
        AppNotification(
            icon: "sparkles", iconColor: .auraSky,
            title: "Günün Önerisi Hazır!", titleEn: "Daily Suggestion Ready!",
            body: "Sabah enerjin için \"Blinding Lights\" - The Weeknd seçildi.",
            bodyEn: "\"Blinding Lights\" - The Weeknd selected for your morning energy.",
            timeAgo: "Bugün, 07:00", timeAgoEn: "Today, 07:00", isNew: true
        ),
        AppNotification(
            icon: "alarm.fill", iconColor: .auraAccent,
            title: "Alarm Kuruldu", titleEn: "Alarm Set",
            body: "Yarın sabah 07:00 için alarmın hazır.",
            bodyEn: "Your alarm is set for tomorrow at 07:00.",
            timeAgo: "Dün, 22:15", timeAgoEn: "Yesterday, 22:15", isNew: true
        ),
        AppNotification(
            icon: "music.note", iconColor: .auraPositive,
            title: "Yeni Tür Denemesi", titleEn: "New Genre Discovery",
            body: "Lo-Fi türünde yeni parçalar seni bekliyor!",
            bodyEn: "New Lo-Fi tracks are waiting for you!",
            timeAgo: "2 gün önce", timeAgoEn: "2 days ago", isNew: false
        ),
        AppNotification(
            icon: "chart.bar.fill", iconColor: .auraSun,
            title: "Haftalık Özet", titleEn: "Weekly Summary",
            body: "Bu hafta 5 farklı şarkı dinledin.",
            bodyEn: "You listened to 5 different songs this week.",
            timeAgo: "3 gün önce", timeAgoEn: "3 days ago", isNew: false
        ),
        AppNotification(
            icon: "heart.fill", iconColor: .auraNegative,
            title: "Favori Tür: Pop", titleEn: "Favorite Genre: Pop",
            body: "Pop türü bu ay en çok önerilen türün oldu.",
            bodyEn: "Pop was your most recommended genre this month.",
            timeAgo: "1 hafta önce", timeAgoEn: "1 week ago", isNew: false
        )
    ]

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var newNotifications: [AppNotification] { notifications.filter(\.isNew) }
    private var earlierNotifications: [AppNotification] { notifications.filter { !$0.isNew } }

    var body: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Your updates" : "Güncellemelerin",
            title: isEnglish ? "Notifications" : "Bildirimler",
            subtitle: isEnglish
                ? "\(newNotifications.count) unread"
                : "\(newNotifications.count) okunmamış bildirim",
            palette: .golden
        ) {
            if !newNotifications.isEmpty {
                notificationSection(
                    title: isEnglish ? "New" : "Yeni",
                    items: newNotifications
                )
            }

            if !earlierNotifications.isEmpty {
                notificationSection(
                    title: isEnglish ? "Earlier" : "Daha önce",
                    items: earlierNotifications
                )
            }
        }
    }

    private func notificationSection(title: String, items: [AppNotification]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(title: title) {
                AuraBadge(text: "\(items.count)")
            }

            VStack(spacing: 12) {
                ForEach(items) { notification in
                    NotificationRow(notification: notification, isEnglish: isEnglish)
                }
            }
        }
    }
}

struct AppNotification: Identifiable {
    let id = UUID()
    let icon: String
    let iconColor: Color
    let title: String
    let titleEn: String
    let body: String
    let bodyEn: String
    let timeAgo: String
    let timeAgoEn: String
    var isNew: Bool = false
}

struct NotificationRow: View {
    let notification: AppNotification
    let isEnglish: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AuraIconTile(systemName: notification.icon, tint: notification.iconColor)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(isEnglish ? notification.titleEn : notification.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.auraInk)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    if notification.isNew {
                        AuraBadge(
                            text: isEnglish ? "NEW" : "YENİ",
                            tint: notification.iconColor,
                            filled: true
                        )
                    }
                }

                Text(isEnglish ? notification.bodyEn : notification.body)
                    .font(.subheadline)
                    .foregroundStyle(Color.auraInkSoft)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                Text(isEnglish ? notification.timeAgoEn : notification.timeAgo)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.auraInkFaint)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard(padding: 16)
        .overlay(alignment: .leading) {
            if notification.isNew {
                // Inset from the edge so it clears the card's rounded corners.
                Capsule()
                    .fill(notification.iconColor)
                    .frame(width: 3)
                    .padding(.vertical, 24)
                    .padding(.leading, 7)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
