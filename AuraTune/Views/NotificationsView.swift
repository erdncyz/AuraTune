import SwiftUI

/// Everything friends sent: follow requests, water reminders, songs and accepted requests.
struct NotificationsView: View {
    @EnvironmentObject private var languageManager: LanguageManager
    @ObservedObject private var social = SocialManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// Songs open over this sheet, not beneath it.
    @StateObject private var router = AppRouter()
    @State private var openFriend: SocialPerson?
    @State private var notice: SocialNotice?
    /// What is newer than this was unread when the list was opened.
    @State private var seenBefore = SocialManager.shared.lastSeen

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    var body: some View {
        let events = social.events
        let new = events.filter { $0.date > seenBefore }
        let earlier = events.filter { $0.date <= seenBefore }

        AuraSheet(
            title: isEnglish ? "Notifications" : "Bildirimler",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            FollowRequestSection(notice: $notice)
            if !new.isEmpty { section(isEnglish ? "New" : "Yeni", new) }
            if !earlier.isEmpty { section(isEnglish ? "Earlier" : "Daha önce", earlier) }
            if events.isEmpty && social.incoming.isEmpty {
                AuraEmptyStateView(
                    systemImage: "bell.fill",
                    title: isEnglish ? "Nothing new" : "Yeni bildirim yok",
                    message: isEnglish
                        ? "Follow requests, water reminders and songs from friends appear here."
                        : "Takip istekleri, arkadaşlarından gelen su hatırlatmaları ve şarkılar burada görünür.",
                    palette: .orchid
                )
            }
        }
        .environmentObject(router)
        .sheet(item: $router.presentedSong) { SongDetailSheet(song: $0) }
        .sheet(item: $openFriend) { FriendDetailView(person: $0) }
        .socialNotice($notice)
        .onAppear { social.markSeen() }
        .onChange(of: events) { _, _ in if scenePhase == .active { social.markSeen() } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { social.markSeen() } }
    }

    private func section(_ title: String, _ events: [SocialEvent]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraSectionHeader(title: title)
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(events) { row($0) }
            }
            .auraCard(padding: 14)
        }
    }

    @ViewBuilder private func row(_ event: SocialEvent) -> some View {
        let name = event.person.name
        let date = event.date.formatted(
            .relative(presentation: .named).locale(Locale(identifier: languageManager.currentLanguage))
        )
        switch event.kind {
        case .song(let song):
            SongRow(song: song, caption: "\(name) · \(date)") { EmptyView() }
        case .water:
            personRow(
                event.person, icon: "drop.fill", tint: .auraWater,
                text: isEnglish ? "\(name) reminded you to drink water" : "\(name) su içmeni hatırlattı", date: date
            )
        case .accepted:
            personRow(
                event.person, icon: "person.2.fill", tint: .auraPositive,
                text: isEnglish ? "\(name) accepted your request" : "\(name) takip isteğini kabul etti", date: date
            )
        }
    }

    private func personRow(_ person: SocialPerson, icon: String, tint: Color, text: String, date: String) -> some View {
        Button {
            AuraHaptics.tap()
            openFriend = person
        } label: {
            HStack(spacing: 12) {
                AuraIconTile(systemName: icon, tint: tint, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.auraInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(date).font(.caption).foregroundStyle(Color.auraInkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.auraInkFaint)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.985))
        .accessibilityElement(children: .combine)
    }
}

/// Opens the notification list, and counts what is unread.
struct NotificationBell: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var languageManager: LanguageManager
    @ObservedObject private var social = SocialManager.shared

    var body: some View {
        let count = social.unreadCount

        AuraIconButton(
            systemName: count > 0 ? "bell.fill" : "bell",
            label: languageManager.currentLanguage == "en" ? "Notifications" : "Bildirimler",
            size: 46
        ) {
            AuraHaptics.tap()
            router.openNotifications()
        }
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text("\(min(count, 99))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 19, minHeight: 19)
                    .background(.auraSunrise, in: Capsule())
                    .offset(x: 3, y: -2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(count > 0 ? "\(count)" : "")
    }
}
