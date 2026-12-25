import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var languageManager: LanguageManager
    @ObservedObject private var social = SocialManager.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var search = ""
    @State private var found: SocialPerson?
    @State private var isSearching = false
    @State private var busy: Set<String> = []
    @State private var notice: SocialNotice?
    @State private var openFriend: SocialPerson?
    @FocusState private var isSearchFocused: Bool

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var inbox: [SocialNudge] { social.nudges.filter { social.isFriend($0.from) } }

    var body: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Together" : "Birlikte",
            title: isEnglish ? "Friends" : "Arkadaşlar",
            subtitle: social.card.map { (isEnglish ? "Your username: @" : "Kullanıcı adın: @") + $0.username },
            palette: .orchid,
            spacing: 24
        ) {
            if social.cardState == .unknown {
                AuraBanner(
                    kind: .warning,
                    message: SocialError.offline.message(isEnglish: isEnglish),
                    actionTitle: isEnglish ? "Retry" : "Tekrar dene",
                    action: { Task { await social.refresh() } }
                )
            }
            searchCard
            if !social.incoming.isEmpty { requestSection }
            friendSection
            if !inbox.isEmpty { inboxSection }
            if !social.outgoing.isEmpty { waitingSection }
        }
        .refreshable { await social.refresh() }
        .socialNotice($notice)
        .sheet(item: $openFriend) { FriendDetailView(person: $0) }
        .onAppear { social.markSeen() }
        .onChange(of: social.nudges) { _, _ in if scenePhase == .active { social.markSeen() } }
        .onDisappear { isSearchFocused = false }
    }

    // MARK: - Search

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraFieldLabel(text: isEnglish ? "Add a friend" : "Arkadaş ekle")
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Text(verbatim: "@").foregroundStyle(Color.auraInkFaint)
                    TextField(isEnglish ? "username" : "kullanıcı adı", text: $search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .submitLabel(.search)
                        .focused($isSearchFocused)
                        .onSubmit(find)
                }
                .auraInput(isFocused: isSearchFocused)

                if isSearching {
                    ProgressView().frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
                } else {
                    AuraIconButton(systemName: "magnifyingglass", label: isEnglish ? "Search" : "Ara", action: find)
                        .disabled(search.isEmpty)
                }
            }

            if let found {
                PersonRow(person: found) {
                    Button(isEnglish ? "Follow" : "Takip et") {
                        perform(found.id, done: isEnglish ? "Request sent" : "İstek gönderildi") {
                            try await social.request(found)
                            self.found = nil
                            search = ""
                        }
                    }
                    .buttonStyle(SocialPillStyle())
                    .disabled(busy.contains(found.id))
                }
                .transition(.opacity)
            }

            if let username = social.card?.username {
                ShareLink(item: isEnglish
                    ? "Follow me on AuraTune: @\(username)"
                    : "AuraTune'da beni takip et: @\(username)") {
                    Label(isEnglish ? "Share my username" : "Kullanıcı adımı paylaş", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.auraAccentText)
                        .frame(minHeight: AuraLayout.minTap)
                }
            }
        }
        .auraCard()
        .onChange(of: search) { _, _ in withAnimation { found = nil } }
    }

    private func find() {
        guard !isSearching, !search.isEmpty else { return }
        isSearching = true
        isSearchFocused = false
        Task {
            defer { isSearching = false }
            do {
                let person = try await social.find(username: search)
                withAnimation { found = person }
            } catch {
                notice = SocialNotice(error: error, isEnglish: isEnglish)
            }
        }
    }

    // MARK: - Lists

    private var requestSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraSectionHeader(title: isEnglish ? "Follow requests" : "Takip istekleri")
            rows(social.incoming) { person in
                PersonRow(person: person) {
                    HStack(spacing: 4) {
                        Button(isEnglish ? "Accept" : "Kabul et") {
                            perform(person.id, done: isEnglish ? "You follow each other" : "Artık takipleşiyorsunuz") {
                                try await social.accept(person)
                            }
                        }
                        .buttonStyle(SocialPillStyle())
                        AuraIconButton(systemName: "xmark", label: isEnglish ? "Decline" : "Reddet", style: .plain) {
                            perform(person.id) { try await social.remove(person) }
                        }
                    }
                    .disabled(busy.contains(person.id))
                }
                .contextMenu {
                    Button(isEnglish ? "Block" : "Engelle", systemImage: "hand.raised", role: .destructive) {
                        perform(person.id, done: isEnglish ? "Blocked" : "Engellendi") { try await social.block(person) }
                    }
                }
            }
        }
    }

    @ViewBuilder private var friendSection: some View {
        if !social.friends.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                AuraSectionHeader(
                    title: isEnglish ? "Today" : "Bugün",
                    subtitle: isEnglish ? "Remind them to drink, or send your song." : "Su içmesini hatırlat ya da şarkını gönder."
                )
                ForEach(social.friends) { friend in
                    FriendCard(
                        person: friend, day: social.shared[friend.id], isEnglish: isEnglish,
                        isBusy: busy.contains(friend.id),
                        onOpen: { AuraHaptics.tap(); openFriend = friend },
                        onWater: {
                            perform(friend.id, done: isEnglish ? "Reminder sent 💧" : "Hatırlatma gönderildi 💧") {
                                try await social.remindWater(friend.id)
                            }
                        },
                        onSong: {
                            perform(friend.id, done: isEnglish ? "Song sent 🎵" : "Şarkı gönderildi 🎵") {
                                try await social.sendSong(social.todaySong, to: friend.id)
                            }
                        }
                    )
                }
            }
        } else if social.hasLoadedFriends {
            AuraEmptyStateView(
                systemImage: "person.2.fill",
                title: isEnglish ? "Better together" : "Birlikte daha güzel",
                message: isEnglish
                    ? "Add a friend by username to remind each other to drink water and share today's song."
                    : "Kullanıcı adıyla arkadaşını ekle; birbirinize su içmeyi hatırlatın, günün şarkısını gönderin.",
                palette: .orchid
            )
        } else {
            AuraSkeleton().frame(height: 132)
        }
    }

    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraSectionHeader(title: isEnglish ? "Sent to you" : "Sana gelenler")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(inbox.prefix(20)) { nudge in
                    let name = social.person(nudge.from)?.name ?? ""
                    let date = nudge.date.formatted(.relative(presentation: .named).locale(Locale(identifier: languageManager.currentLanguage)))
                    if let song = nudge.song {
                        SongRow(song: song, caption: "\(name) · \(date)") { EmptyView() }
                    } else {
                        HStack(spacing: 12) {
                            AuraIconTile(systemName: "drop.fill", tint: .auraWater, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isEnglish ? "\(name) reminded you to drink water" : "\(name) su içmeni hatırlattı")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.auraInk)
                                Text(date).font(.caption).foregroundStyle(Color.auraInkSoft)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .auraCard(padding: 14)
        }
    }

    private var waitingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraSectionHeader(title: isEnglish ? "Waiting for an answer" : "Yanıt bekleyenler")
            rows(social.outgoing) { person in
                PersonRow(person: person) {
                    Button(isEnglish ? "Withdraw" : "Geri çek") {
                        perform(person.id) { try await social.remove(person) }
                    }
                    .buttonStyle(SocialPillStyle(isQuiet: true))
                    .disabled(busy.contains(person.id))
                }
            }
        }
    }

    private func rows<Row: View>(_ people: [SocialPerson], @ViewBuilder row: @escaping (SocialPerson) -> Row) -> some View {
        VStack(spacing: 12) { ForEach(people) { row($0) } }.auraCard(padding: 14)
    }

    private func perform(_ id: String, done: String? = nil, _ action: @escaping () async throws -> Void) {
        guard busy.insert(id).inserted else { return }
        Task {
            defer { busy.remove(id) }
            do {
                try await action()
                AuraHaptics.success()
                if let done { notice = SocialNotice(text: done, isError: false) }
            } catch {
                AuraHaptics.warning()
                notice = SocialNotice(error: error, isEnglish: isEnglish)
            }
        }
    }
}

// MARK: - Pieces

struct SocialNotice: Equatable {
    let text: String
    let isError: Bool

    init(text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }

    init(error: Error, isEnglish: Bool) {
        self.init(text: SocialError(error).message(isEnglish: isEnglish), isError: true)
    }
}

extension View {
    /// A short message at the top that leaves by itself.
    func socialNotice(_ notice: Binding<SocialNotice?>) -> some View {
        overlay(alignment: .top) {
            if let shown = notice.wrappedValue {
                AuraToast(
                    systemImage: shown.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill",
                    text: shown.text, tint: shown.isError ? .auraCaution : .auraPositive
                )
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: shown) {
                        UIAccessibility.post(notification: .announcement, argument: shown.text)
                        try? await Task.sleep(for: .seconds(2.6))
                        if !Task.isCancelled { notice.wrappedValue = nil }
                    }
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: notice.wrappedValue)
    }
}

struct SocialPillStyle: ButtonStyle {
    var isQuiet = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.bold))
            .foregroundStyle(isQuiet ? Color.auraInk : .white)
            .fixedSize()
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isQuiet ? AnyShapeStyle(Color.auraFill) : AnyShapeStyle(LinearGradient.auraSunrise), in: Capsule())
            .frame(minHeight: AuraLayout.minTap)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.5)
    }
}

struct PersonAvatar: View {
    let person: SocialPerson
    var size: CGFloat = 46

    var body: some View {
        Text(person.emoji ?? person.initials)
            .font(.system(size: size * (person.emoji == nil ? 0.36 : 0.54), weight: .bold, design: .serif))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background { AuraBackdrop(palette: .seeded(person.id)).clipShape(Circle()) }
            .accessibilityHidden(true)
    }
}

struct PersonRow<Trailing: View>: View {
    let person: SocialPerson
    /// Very large text leaves no room for the name next to buttons; they go below it.
    var stacksForLargeText = true
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if stacksForLargeText && dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                identity
                trailing()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 12) {
                identity
                trailing()
            }
        }
    }

    private var identity: some View {
        HStack(spacing: 12) {
            PersonAvatar(person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.headline).foregroundStyle(Color.auraInk)
                Text(verbatim: "@\(person.username)").font(.caption).foregroundStyle(Color.auraInkSoft)
            }
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
    }
}

private struct FriendCard: View {
    let person: SocialPerson
    let day: SharedDay?
    let isEnglish: Bool
    let isBusy: Bool
    let onOpen: () -> Void
    let onWater: () -> Void
    let onSong: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let buttons = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))

        VStack(alignment: .leading, spacing: 16) {
            Button(action: onOpen) {
                PersonRow(person: person, stacksForLargeText: false) {
                    if let glasses = day?.glasses, let goal = day?.goal {
                        ZStack {
                            AuraProgressRing(progress: Double(glasses) / Double(goal), lineWidth: 5)
                            Text("\(glasses)/\(goal)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.auraInk)
                                .minimumScaleFactor(0.6)
                                .padding(8)
                        }
                        .frame(width: 50, height: 50)
                        .accessibilityElement()
                        .accessibilityLabel(isEnglish ? "\(glasses) of \(goal) glasses" : "\(goal) bardağın \(glasses) tanesi")
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.auraInkFaint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(AuraPressStyle(scale: 0.985))

            buttons {
                Button(action: onWater) {
                    Label(isEnglish ? "Remind" : "Su hatırlat", systemImage: "drop.fill")
                }
                .buttonStyle(AuraSecondaryButtonStyle(tint: .auraWater, height: 46))
                Button(action: onSong) {
                    Label(isEnglish ? "Send song" : "Şarkı gönder", systemImage: "music.note")
                }
                .buttonStyle(AuraSecondaryButtonStyle(tint: .auraAccentText, height: 46))
            }
            .disabled(isBusy)
        }
        .auraCard(padding: 16)
    }
}
