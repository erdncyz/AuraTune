import SwiftUI

/// What one friend shares, and everything that can be sent to them.
struct FriendDetailView: View {
    let person: SocialPerson

    @EnvironmentObject private var languageManager: LanguageManager
    @EnvironmentObject private var favoritesManager: FavoritesManager
    @ObservedObject private var social = SocialManager.shared
    @Environment(\.dismiss) private var dismiss
    @StateObject private var router = AppRouter()
    @State private var isBusy = false
    @State private var notice: SocialNotice?
    @State private var confirms: Confirmation?
    @State private var showsReport = false
    @State private var showsSongs = false

    private enum Confirmation: Identifiable {
        case remove, block
        var id: Self { self }
    }

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var day: SharedDay? { social.shared[person.id] }

    var body: some View {
        AuraSheet(
            eyebrow: "@\(person.username)",
            title: person.name,
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            waterCard
            sendCard
            likesSection
            safetyCard
        }
        .environmentObject(router)
        .sheet(item: $router.presentedSong) { SongDetailSheet(song: $0) }
        .sheet(isPresented: $showsSongs) { songPicker }
        .socialNotice($notice)
        .alert(
            confirms == .block
                ? (isEnglish ? "Block \(person.name)?" : "\(person.name) engellensin mi?")
                : (isEnglish ? "Stop following each other?" : "Takipleşme bitsin mi?"),
            isPresented: Binding(get: { confirms != nil }, set: { if !$0 { confirms = nil } }),
            presenting: confirms
        ) { action in
            Button(isEnglish ? "Cancel" : "Vazgeç", role: .cancel) {}
            Button(action == .block ? (isEnglish ? "Block" : "Engelle") : (isEnglish ? "Remove" : "Bırak"), role: .destructive) {
                perform(closes: true) {
                    if action == .block { try await social.block(person) } else { try await social.remove(person) }
                }
            }
        } message: { action in
            Text(action == .block
                ? (isEnglish ? "They can no longer find you, see what you share or send you anything." : "Seni bulamaz, paylaştıklarını göremez ve sana bir şey gönderemez.")
                : (isEnglish ? "You will no longer see each other's water and songs." : "Artık birbirinizin suyunu ve şarkılarını göremezsiniz."))
        }
        .confirmationDialog(isEnglish ? "Why are you reporting?" : "Neden şikâyet ediyorsun?", isPresented: $showsReport, titleVisibility: .visible) {
            ForEach(SocialReportReason.allCases) { reason in
                Button(reason.title(isEnglish: isEnglish)) {
                    perform(done: isEnglish ? "Thanks, we'll look into it" : "Teşekkürler, inceleyeceğiz") {
                        try await social.report(person, reason: reason)
                    }
                }
            }
        }
    }

    private var waterCard: some View {
        HStack(spacing: 20) {
            if let glasses = day?.glasses, let goal = day?.goal {
                ZStack {
                    AuraProgressRing(progress: Double(glasses) / Double(goal), lineWidth: 10)
                    Image(systemName: "drop.fill").font(.title2).foregroundStyle(Color.auraWater)
                }
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isEnglish ? "Water today" : "Bugün içtiği su").auraEyebrow(.auraWater)
                    Text(isEnglish ? "\(glasses) of \(goal) glasses" : "\(glasses) / \(goal) bardak")
                        .font(.auraTitle2).foregroundStyle(Color.auraInk)
                    Text(glasses >= goal
                        ? (isEnglish ? "Goal reached 🎉" : "Hedefine ulaştı 🎉")
                        : "\((Double(glasses) * 0.25).formatted(.number.locale(Locale(identifier: languageManager.currentLanguage)))) L")
                        .font(.subheadline).foregroundStyle(Color.auraInkSoft)
                }
            } else {
                AuraIconTile(systemName: "eye.slash", tint: .auraInkSoft)
                Text(isEnglish ? "Doesn't share water" : "Su bilgisini paylaşmıyor")
                    .font(.subheadline).foregroundStyle(Color.auraInkSoft)
            }
            Spacer(minLength: 0)
        }
        .auraCard()
    }

    private var sendCard: some View {
        VStack(spacing: 12) {
            Button {
                perform(done: isEnglish ? "Reminder sent 💧" : "Hatırlatma gönderildi 💧") { try await social.remindWater(person.id) }
            } label: {
                Label(isEnglish ? "Remind to drink water" : "Su içmesini hatırlat", systemImage: "drop.fill")
            }
            .buttonStyle(AuraPrimaryButtonStyle(tint: .auraWater))

            if let song = social.todaySong {
                Button { send(song) } label: {
                    Label(isEnglish ? "Send today's song" : "Günün şarkısını gönder", systemImage: "music.note")
                }
                .buttonStyle(AuraPrimaryButtonStyle())
                Text("\(song.title) · \(song.artist)")
                    .font(.footnote).foregroundStyle(Color.auraInkSoft).lineLimit(1)
            }
            if !favoritesManager.favorites.isEmpty {
                Button(isEnglish ? "Choose from my likes" : "Beğendiklerimden seç") { showsSongs = true }
                    .buttonStyle(AuraSecondaryButtonStyle())
            }
        }
        .disabled(isBusy)
    }

    @ViewBuilder private var likesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraSectionHeader(title: isEnglish ? "Liked songs" : "Beğendiği şarkılar")
            if let likes = day?.likes, !likes.isEmpty {
                LazyVStack(spacing: 4) {
                    ForEach(likes) { song in SongRow(song: song) { EmptyView() } }
                }
                .auraCard(padding: 14)
            } else {
                Text(day?.likes == nil
                    ? (isEnglish ? "Doesn't share liked songs." : "Beğendiği şarkıları paylaşmıyor.")
                    : (isEnglish ? "No liked songs yet." : "Henüz beğendiği şarkı yok."))
                    .font(.subheadline).foregroundStyle(Color.auraInkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auraCard()
            }
        }
    }

    private var safetyCard: some View {
        VStack(spacing: 0) {
            safetyButton("person.badge.minus", isEnglish ? "Unfollow" : "Takibi bırak", .auraInkSoft) { confirms = .remove }
            AuraDivider(leading: 52)
            safetyButton("hand.raised", isEnglish ? "Block" : "Engelle", .auraNegative) { confirms = .block }
            AuraDivider(leading: 52)
            safetyButton("exclamationmark.bubble", isEnglish ? "Report" : "Şikâyet et", .auraNegative) { showsReport = true }
        }
        .auraCard(padding: 14)
    }

    private func safetyButton(_ icon: String, _ title: String, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                AuraIconTile(systemName: icon, tint: tint, size: 38)
                Text(title).font(.body.weight(.medium)).foregroundStyle(tint == .auraNegative ? tint : Color.auraInk)
                Spacer(minLength: 0)
            }
            .padding(6)
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.985))
    }

    private var songPicker: some View {
        AuraSheet(
            title: isEnglish ? "Choose a song" : "Şarkı seç",
            subtitle: isEnglish ? "\(person.name) gets it as a notification." : "\(person.name) bunu bildirim olarak alacak.",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { showsSongs = false }
        ) {
            LazyVStack(spacing: 4) {
                ForEach(favoritesManager.favorites) { song in
                    Button {
                        showsSongs = false
                        send(song)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.auraInk)
                                Text(song.artist).font(.caption).foregroundStyle(Color.auraInkSoft)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "paperplane.fill").foregroundStyle(Color.auraAccent)
                        }
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(AuraPressStyle(scale: 0.985))
                }
            }
            .auraCard()
        }
    }

    private func send(_ song: SongSuggestion) {
        perform(done: isEnglish ? "Song sent 🎵" : "Şarkı gönderildi 🎵") { try await social.sendSong(song, to: person.id) }
    }

    private func perform(done: String? = nil, closes: Bool = false, _ action: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await action()
                AuraHaptics.success()
                if closes { dismiss() } else if let done { notice = SocialNotice(text: done, isError: false) }
            } catch {
                AuraHaptics.warning()
                notice = SocialNotice(error: error, isEnglish: isEnglish)
            }
        }
    }
}

/// The part of the profile page about friends: username, what they see, who is blocked.
struct SocialSettingsSection: View {
    let isEnglish: Bool
    @ObservedObject private var social = SocialManager.shared
    @State private var editsUsername = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Friends & privacy" : "Arkadaşlar ve gizlilik",
                subtitle: isEnglish ? "Only people you accepted see this. Medicines are never shared." : "Yalnızca kabul ettiğin kişiler görür. İlaçların hiçbir zaman paylaşılmaz."
            )
            VStack(spacing: 16) {
                AuraSettingRow(
                    systemImage: "at", title: isEnglish ? "Username" : "Kullanıcı adı",
                    subtitle: social.card.map { "@\($0.username)" },
                    stacksControl: true
                ) {
                    Button(isEnglish ? "Change" : "Değiştir") { editsUsername = true }
                        .buttonStyle(SocialPillStyle(isQuiet: true))
                }
                AuraSettingRow(
                    systemImage: "drop.fill", tint: .auraWater,
                    title: isEnglish ? "Share water" : "Su miktarımı paylaş",
                    stacksControl: true
                ) {
                    Toggle("", isOn: Binding(get: { social.showsWater }, set: social.setShowsWater)).labelsHidden()
                        .accessibilityLabel(isEnglish ? "Share water" : "Su miktarımı paylaş")
                }
                AuraSettingRow(
                    systemImage: "heart.fill", tint: .auraNegative,
                    title: isEnglish ? "Share liked songs" : "Beğendiğim şarkıları paylaş",
                    stacksControl: true
                ) {
                    Toggle("", isOn: Binding(get: { social.showsLikes }, set: social.setShowsLikes)).labelsHidden()
                        .accessibilityLabel(isEnglish ? "Share liked songs" : "Beğendiğim şarkıları paylaş")
                }
                ForEach(social.blocks) { block in
                    AuraSettingRow(
                        systemImage: "hand.raised.fill", tint: .auraInkSoft,
                        title: block.name, subtitle: isEnglish ? "Blocked" : "Engellendi",
                        stacksControl: true
                    ) {
                        Button(isEnglish ? "Unblock" : "Kaldır") {
                            Task {
                                do {
                                    try await social.unblock(block)
                                    failure = nil
                                } catch {
                                    failure = SocialError(error).message(isEnglish: isEnglish)
                                }
                            }
                        }
                        .buttonStyle(SocialPillStyle(isQuiet: true))
                    }
                }
                if let failure { AuraBanner(kind: .error, message: failure) }
            }
            .auraCard()
        }
        .sheet(isPresented: $editsUsername) { UsernameView(onClose: { editsUsername = false }) }
    }
}
