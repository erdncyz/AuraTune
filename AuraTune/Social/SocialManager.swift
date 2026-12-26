import Combine
import FirebaseAuth
import FirebaseFirestore
import SwiftUI
import UIKit

/// Friends, what they share, and what they send each other. Who may do what is
/// enforced by firebase/firestore.rules, not here.
final class SocialManager: ObservableObject {
    static let shared = SocialManager()

    enum CardState {
        case loading
        /// The account has no username yet and has to choose one.
        case missing
        case ready
        /// Could not be read. The rest of the app works without it.
        case unknown
    }

    @Published private(set) var cardState: CardState = .loading
    @Published private(set) var card: SocialPerson?
    @Published private(set) var friends: [SocialPerson] = []
    @Published private(set) var incoming: [SocialPerson] = []
    @Published private(set) var outgoing: [SocialPerson] = []
    @Published private(set) var shared: [String: SharedDay] = [:]
    @Published private(set) var nudges: [SocialNudge] = []
    @Published private(set) var blocks: [SocialBlock] = []
    @Published private(set) var showsWater = true
    @Published private(set) var showsLikes = true
    @Published private(set) var hasLoadedFriends = false
    /// Counts taps on friend notifications, which open the notification list.
    @Published private(set) var openRequests = 0
    /// Today's pick as Home shows it.
    @Published var homeSong: SongSuggestion?

    private let db = Firestore.firestore()
    private var uid: String?
    private var listeners: [ListenerRegistration] = []
    private var sharedListeners: [String: ListenerRegistration] = [:]
    private var people: [String: SocialPerson] = [:]
    private var friendshipDocs: [SocialFriendship] = []
    private var subscriptions: Set<AnyCancellable> = []
    private var publishTask: Task<Void, Never>?
    private var hasLoadedPreferences = false
    private var lastPublished: NSDictionary?

    private var isEnglish: Bool { LanguageManager.shared.currentLanguage == "en" }
    /// Requests, which wait for an answer, and what arrived since the notifications were last open.
    var unreadCount: Int { incoming.count + events.filter { $0.date > lastSeen }.count }
    /// Up to when the notifications have been looked at.
    @Published private(set) var lastSeen = Date.distantPast
    /// What friends sent and which requests they accepted, newest first.
    var events: [SocialEvent] {
        let sent = nudges.compactMap { nudge in
            friends.first { $0.id == nudge.from }.map { SocialEvent(nudge: nudge, person: $0) }
        }
        let limit = Date().addingTimeInterval(-Self.keptFor)
        let accepted = friendshipDocs.compactMap { friendship -> SocialEvent? in
            guard friendship.isMine, let date = friendship.acceptedAt, date > limit,
                  let person = friends.first(where: { $0.id == friendship.other }) else { return nil }
            return SocialEvent(id: "accept_\(person.id)", person: person, kind: .accepted, date: date)
        }
        return (sent + accepted).sorted { $0.date > $1.date }
    }
    private static let keptFor: TimeInterval = 7 * 86_400

    private init() {}

    func start() {
        guard subscriptions.isEmpty else { return }
        #if DEBUG
        if AuraDebugPreview.screen != nil {
            showSamples()
            return
        }
        #endif
        // A notification button can start the app without its window.
        if FirebaseManager.shared.currentUser == nil, AuraRuntime.isSignedIn {
            FirebaseManager.shared.currentUser = Auth.auth().currentUser
        }
        FirebaseManager.shared.$currentUser
            .map { user in user.flatMap { $0.isAnonymous ? nil : $0.uid } }
            .removeDuplicates()
            .sink { [weak self] uid in self?.open(uid) }
            .store(in: &subscriptions)
        FirebaseManager.shared.$userProfile
            .compactMap { $0?.name }
            .removeDuplicates()
            .sink { [weak self] name in self?.updateName(name) }
            .store(in: &subscriptions)
        RemindersManager.shared.$waterSettings.map { _ in () }
            .merge(with: FavoritesManager.shared.$favorites.map { _ in () })
            .sink { [weak self] in self?.schedulePublish() }
            .store(in: &subscriptions)
    }

    // MARK: - Account

    private func open(_ newUID: String?) {
        guard newUID != uid else { return }
        close()
        uid = newUID
        guard let uid = newUID else { return }

        lastSeen = UserDefaults.standard.object(forKey: "socialSeen.\(uid)") as? Date ?? Date()
        if let saved = UserDefaults.standard.dictionary(forKey: "socialCard.\(uid)"),
           let known = SocialPerson(id: uid, data: saved) {
            card = known
            cardState = .ready
        }
        listen(uid)
        Task { await loadCard() }
        PushService.shared.registerIfAllowed()
    }

    private func close() {
        listeners.forEach { $0.remove() }
        sharedListeners.values.forEach { $0.remove() }
        publishTask?.cancel()
        listeners = []
        sharedListeners = [:]
        people = [:]
        friendshipDocs = []
        friends = []; incoming = []; outgoing = []
        shared = [:]; nudges = []; blocks = []
        card = nil
        cardState = .loading
        hasLoadedFriends = false
        hasLoadedPreferences = false
        lastPublished = nil
        showsWater = true
        showsLikes = true
        homeSong = nil
    }

    func loadCard() async {
        guard let uid else { return }
        do {
            let document = try await db.collection("social").document(uid).getDocument()
            guard uid == self.uid else { return }
            if let found = SocialPerson(id: uid, data: document.data()) {
                keep(found)
                if let name = FirebaseManager.shared.userProfile?.name { updateName(name) }
            } else if !document.metadata.isFromCache {
                card = nil
                cardState = .missing
            } else if card == nil {
                cardState = .unknown
            }
        } catch {
            if uid == self.uid, card == nil { cardState = .unknown }
        }
    }

    private func keep(_ person: SocialPerson) {
        card = person
        cardState = .ready
        UserDefaults.standard.set(person.data, forKey: "socialCard.\(person.id)")
    }

    static func cleanName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
    }

    private func updateName(_ name: String) {
        let name = Self.cleanName(name)
        guard var card, card.id == uid, !name.isEmpty, card.name != name else { return }
        card.name = name
        keep(card)
        db.collection("social").document(card.id).setData(card.data)
    }

    static func normalized(username: String) -> String {
        var text = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: Locale(identifier: "en"))
        if text.hasPrefix("@") { text.removeFirst() }
        return text
    }

    static func isValid(username: String) -> Bool {
        username.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil
    }

    func claim(username: String) async throws {
        guard let uid else { throw SocialError.failed }
        let username = Self.normalized(username: username)
        guard Self.isValid(username: username) else { throw SocialError.usernameInvalid }
        let old = card?.username
        guard username != old else { return }
        let name = Self.cleanName(FirebaseManager.shared.userProfile?.name ?? card?.name ?? username)
        let person = SocialPerson(id: uid, username: username, name: name.isEmpty ? username : name, emoji: card?.emoji)
        let names = db.collection("usernames")
        let ownCard = db.collection("social").document(uid)

        try await commit { transaction in
            let taken = try transaction.getDocument(names.document(username))
            if taken.exists {
                guard taken.data()?["uid"] as? String == uid else { throw SocialError.usernameTaken }
            } else {
                transaction.setData(["uid": uid], forDocument: names.document(username))
            }
            transaction.setData(person.data, forDocument: ownCard)
            if let old { transaction.deleteDocument(names.document(old)) }
        }
        keep(person)
        schedulePublish()
    }

    /// - Parameter emoji: nil shows the initials again.
    func choose(emoji: String?) async throws {
        guard var card, card.id == uid else { throw SocialError.failed }
        card.emoji = emoji
        let document = db.collection("social").document(card.id)
        try await commit { [data = card.data] in $0.setData(data, forDocument: document) }
        keep(card)
    }

    /// Part of deleting an account: everything friends could still see.
    func deleteEverything(of user: User) async throws {
        let uid = user.uid
        // First, so that a server out of reach leaves the account whole.
        try await PushService.shared.forgetAccount(user)
        publishTask?.cancel()
        lastPublished = nil
        let friendships = try await db.collection("friendships").whereField("members", arrayContains: uid).getDocuments(source: .server)
        let received = try await db.collection("nudges").whereField("to", isEqualTo: uid).getDocuments(source: .server)
        let sent = try await db.collection("nudges").whereField("from", isEqualTo: uid).getDocuments(source: .server)
        let blocked = try await db.collection("blocks").whereField("blocker", isEqualTo: uid).getDocuments(source: .server)
        let own = try await db.collection("social").document(uid).getDocument(source: .server)

        var references = [friendships, received, sent, blocked].flatMap { $0.documents.map(\.reference) }
        references.append(db.collection("shared").document(uid))
        for start in stride(from: 0, to: references.count, by: 400) {
            let batch = db.batch()
            references[start..<min(start + 400, references.count)].forEach { batch.deleteDocument($0) }
            try await batch.commit()
        }
        if let username = own.data()?["username"] as? String {
            let batch = db.batch()
            batch.deleteDocument(db.collection("usernames").document(username))
            batch.deleteDocument(own.reference)
            try await batch.commit()
        }
        UserDefaults.standard.removeObject(forKey: "socialCard.\(uid)")
    }

    // MARK: - Listening

    private func listen(_ uid: String) {
        listeners = [
            db.collection("friendships").whereField("members", arrayContains: uid)
                .addSnapshotListener { [weak self] snapshot, _ in
                    guard let self, let snapshot, uid == self.uid else { return }
                    self.friendshipDocs = snapshot.documents.compactMap { document in
                        let data = document.data()
                        guard let other = (data["members"] as? [String])?.first(where: { $0 != uid }),
                              let status = data["status"] as? String else { return nil }
                        return SocialFriendship(
                            other: other, status: status, isMine: data["requestedBy"] as? String == uid,
                            acceptedAt: (data["acceptedAt"] as? Timestamp)?.dateValue()
                        )
                    }
                    self.followFriends()
                    Task { await self.refreshPeople() }
                },
            db.collection("nudges").whereField("to", isEqualTo: uid)
                .addSnapshotListener { [weak self] snapshot, _ in
                    guard let self, let snapshot, uid == self.uid else { return }
                    let all = snapshot.documents.compactMap { SocialNudge(id: $0.documentID, data: $0.data()) }
                    let limit = Date().addingTimeInterval(-Self.keptFor)
                    self.nudges = all.filter { $0.date > limit }.sorted { $0.date > $1.date }
                    for old in all where old.date <= limit {
                        self.db.collection("nudges").document(old.id).delete()
                    }
                },
            db.collection("blocks").whereField("blocker", isEqualTo: uid)
                .addSnapshotListener { [weak self] snapshot, _ in
                    guard let self, let snapshot, uid == self.uid else { return }
                    self.blocks = snapshot.documents.compactMap { document in
                        guard let blocked = document.data()["blocked"] as? String else { return nil }
                        return SocialBlock(id: blocked, name: document.data()["name"] as? String ?? "?")
                    }.sorted { $0.name < $1.name }
                },
            db.collection("shared").document(uid)
                .addSnapshotListener { [weak self] snapshot, _ in
                    guard let self, let snapshot, uid == self.uid else { return }
                    // Offline and never read before: what was chosen is not known.
                    guard snapshot.exists || !snapshot.metadata.isFromCache else { return }
                    self.showsWater = snapshot.data()?["showsWater"] as? Bool ?? true
                    self.showsLikes = snapshot.data()?["showsLikes"] as? Bool ?? true
                    if !self.hasLoadedPreferences {
                        self.hasLoadedPreferences = true
                        self.schedulePublish()
                    }
                }
        ]
    }

    private func followFriends() {
        let accepted = Set(friendshipDocs.filter { $0.status == "accepted" }.map(\.other))
        for (id, listener) in sharedListeners where !accepted.contains(id) {
            listener.remove()
            sharedListeners[id] = nil
            shared[id] = nil
        }
        for id in accepted where sharedListeners[id] == nil {
            sharedListeners[id] = db.collection("shared").document(id)
                .addSnapshotListener { [weak self] snapshot, error in
                    guard let self, self.sharedListeners[id] != nil else { return }
                    if let data = snapshot?.data() { self.shared[id] = SharedDay(data: data) }
                    // A refused listener is over; the next change of friends starts it again.
                    if error != nil { self.sharedListeners[id] = nil }
                }
        }
    }

    private func refreshPeople() async {
        let opened = uid
        let missing = friendshipDocs.map(\.other).filter { people[$0] == nil }
        await withTaskGroup(of: SocialPerson?.self) { group in
            for id in missing {
                group.addTask { @MainActor in
                    let document = try? await self.db.collection("social").document(id).getDocument()
                    return SocialPerson(id: id, data: document?.data())
                }
            }
            for await person in group {
                if let person, opened == uid { people[person.id] = person }
            }
        }
        guard opened == uid else { return }
        func list(_ isIncluded: (SocialFriendship) -> Bool) -> [SocialPerson] {
            friendshipDocs.filter(isIncluded).compactMap { people[$0.other] }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
            friends = list { $0.status == "accepted" }
            incoming = list { $0.status == "pending" && !$0.isMine }
            outgoing = list { $0.status == "pending" && $0.isMine }
            hasLoadedFriends = true
        }
    }

    /// Pull to refresh, and coming back to the app: names and a new day.
    func refresh() async {
        guard uid != nil else { return }
        if cardState != .ready { await loadCard() }
        people = [:]
        sharedListeners.values.forEach { $0.remove() }
        sharedListeners = [:]
        followFriends()
        await refreshPeople()
        schedulePublish()
    }

    func isFriend(_ id: String) -> Bool { friends.contains { $0.id == id } }
    func person(_ id: String) -> SocialPerson? { people[id] ?? friends.first { $0.id == id } }

    func markSeen() {
        guard let latest = events.first?.date, latest > lastSeen else { return }
        lastSeen = latest
        guard let uid else { return }
        UserDefaults.standard.set(latest, forKey: "socialSeen.\(uid)")
    }

    // MARK: - Following

    private func friendship(with other: String) throws -> DocumentReference {
        guard let uid else { throw SocialError.failed }
        return db.collection("friendships").document([uid, other].sorted().joined(separator: "_"))
    }

    func find(username: String) async throws -> SocialPerson {
        let username = Self.normalized(username: username)
        guard Self.isValid(username: username) else { throw SocialError.usernameInvalid }
        do {
            let name = try await db.collection("usernames").document(username).getDocument(source: .server)
            guard let id = name.data()?["uid"] as? String else { throw SocialError.notFound }
            if id == uid { throw SocialError.yourself }
            guard let person = try await SocialPerson(
                id: id, data: db.collection("social").document(id).getDocument(source: .server).data()
            ) else { throw SocialError.notFound }
            return person
        } catch let error as NSError where error.domain == FirestoreErrorDomain
            && error.code == FirestoreErrorCode.permissionDenied.rawValue {
            // They blocked this account, which it is not told.
            throw SocialError.notFound
        } catch {
            throw SocialError(error)
        }
    }

    func request(_ person: SocialPerson) async throws {
        guard let uid else { throw SocialError.failed }
        if isFriend(person.id) { throw SocialError.alreadyFriends }
        if outgoing.contains(person) { throw SocialError.alreadyAsked }
        // They asked first: this is a yes.
        if incoming.contains(where: { $0.id == person.id }) { return try await accept(person) }
        let document = try friendship(with: person.id)
        try await commit { transaction in
            transaction.setData([
                "members": [uid, person.id].sorted(),
                "requestedBy": uid,
                "status": "pending",
                "createdAt": FieldValue.serverTimestamp()
            ], forDocument: document)
        }
        people[person.id] = person
        await PushService.shared.announce(.request, id: document.documentID)
    }

    func accept(_ person: SocialPerson) async throws {
        let document = try friendship(with: person.id)
        try await commit { transaction in
            transaction.updateData(["status": "accepted", "acceptedAt": FieldValue.serverTimestamp()], forDocument: document)
        }
        await PushService.shared.announce(.accept, id: document.documentID)
    }

    /// Declines, withdraws or ends it, whichever stage it is in. The other side is not told.
    func remove(_ person: SocialPerson) async throws {
        let document = try friendship(with: person.id)
        try await commit { $0.deleteDocument(document) }
    }

    func block(_ person: SocialPerson) async throws {
        guard let uid else { throw SocialError.failed }
        let document = try friendship(with: person.id)
        let hasFriendship = friendshipDocs.contains { $0.other == person.id }
        let block = db.collection("blocks").document("\(uid)_\(person.id)")
        try await commit { transaction in
            transaction.setData([
                "blocker": uid, "blocked": person.id, "name": person.name, "createdAt": FieldValue.serverTimestamp()
            ], forDocument: block)
            if hasFriendship { transaction.deleteDocument(document) }
        }
    }

    func unblock(_ block: SocialBlock) async throws {
        guard let uid else { throw SocialError.failed }
        let document = db.collection("blocks").document("\(uid)_\(block.id)")
        try await commit { $0.deleteDocument(document) }
    }

    func report(_ person: SocialPerson, reason: SocialReportReason) async throws {
        guard let uid else { throw SocialError.failed }
        let document = db.collection("reports").document()
        try await commit { transaction in
            transaction.setData([
                "reporter": uid, "reported": person.id, "reason": reason.rawValue,
                "createdAt": FieldValue.serverTimestamp()
            ], forDocument: document)
        }
    }

    // MARK: - Sending

    /// Today's pick, once the day has one.
    var todaySong: SongSuggestion? { homeSong ?? NotificationManager.shared.songAnnouncedToday()?.song }

    func remindWater(_ friend: String) async throws {
        try await send(.water, to: friend, song: nil)
    }

    func sendSong(_ song: SongSuggestion?, to friend: String) async throws {
        guard let song else { throw SocialError.noSong }
        try await send(.song, to: friend, song: song)
    }

    private func send(_ kind: SocialNudge.Kind, to friend: String, song: SongSuggestion?) async throws {
        guard let uid else { throw SocialError.failed }
        let slot = Int(Date().timeIntervalSince1970 / 900)
        let document = db.collection("nudges").document("\(uid)_\(friend)_\(kind.rawValue)_\(slot)")
        var data: [String: Any] = [
            "from": uid, "to": friend, "kind": kind.rawValue, "createdAt": FieldValue.serverTimestamp()
        ]
        if let song {
            data["title"] = String(song.title.prefix(100))
            data["artist"] = String(song.artist.prefix(100))
        }
        do {
            try await commit { $0.setData(data, forDocument: document) }
        } catch SocialError.failed where isFriend(friend) {
            // The rules take one of a kind every 15 minutes.
            throw SocialError.tooSoon
        }
        await PushService.shared.announce(.nudge, id: document.documentID)
    }

    /// A transaction fails without a connection, where a plain write would wait for one.
    private func commit(_ body: @escaping (FirebaseFirestore.Transaction) throws -> Void) async throws {
        do {
            // Firestore runs this on a queue of its own.
            _ = try await db.runTransaction { @Sendable transaction, errorPointer in
                do {
                    try body(transaction)
                } catch let error as SocialError {
                    errorPointer?.pointee = NSError(domain: "SocialError", code: 0, userInfo: ["error": error])
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        } catch {
            throw ((error as NSError).userInfo["error"] as? SocialError) ?? SocialError(error)
        }
    }

    // MARK: - Sharing

    func setShowsWater(_ isOn: Bool) {
        showsWater = isOn
        schedulePublish(after: 0)
    }

    func setShowsLikes(_ isOn: Bool) {
        showsLikes = isOn
        schedulePublish(after: 0)
    }

    private func schedulePublish(after delay: TimeInterval = 1.5) {
        guard let uid, hasLoadedPreferences, cardState == .ready else { return }
        publishTask?.cancel()
        // A glass logged from a notification is still sent before iOS suspends the app.
        var background = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard background != .invalid else { return }
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        background = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
        publishTask = Task {
            defer { end() }
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, uid == self.uid else { return }
            await publish(uid)
        }
    }

    private func publish(_ uid: String) async {
        let water = RemindersManager.shared.waterSettings
        let calendar = Calendar.current
        var data: [String: Any] = ["showsWater": showsWater, "showsLikes": showsLikes]
        // What is hidden is not stored either.
        if showsWater {
            data["glasses"] = calendar.isDateInToday(water.lastLogDate) ? water.glassesToday : 0
            data["goal"] = water.dailyGoalGlasses
            data["dayEnds"] = Timestamp(date: calendar.startOfDay(for: Date()).addingTimeInterval(86_400))
        }
        if showsLikes {
            data["likes"] = FavoritesManager.shared.favorites.prefix(50).map { ["title": $0.title, "artist": $0.artist] }
        }
        guard lastPublished != data as NSDictionary else { return }
        let signature = data as NSDictionary
        data["updatedAt"] = FieldValue.serverTimestamp()
        do {
            try await db.collection("shared").document(uid).setData(data)
            if uid == self.uid { lastPublished = signature }
        } catch {
            print("Sharing failed: \(error)")
        }
    }

    // MARK: - Notifications

    enum NotificationAction {
        static let drank = "FRIEND_DRANK"
        static let waterBack = "FRIEND_WATER_BACK"
        static let listen = "FRIEND_LISTEN"
        static let like = "FRIEND_LIKE"
        static let songBack = "FRIEND_SONG_BACK"
        static let accept = "FRIEND_ACCEPT_REQUEST"
        static let decline = "FRIEND_DECLINE_REQUEST"
    }

    /// The buttons also show on Apple Watch, and run here on the iPhone.
    static func notificationCategories(isEnglish: Bool, container: WaterContainer) -> [UNNotificationCategory] {
        func action(_ id: String, _ english: String, _ turkish: String, _ icon: String, _ options: UNNotificationActionOptions = []) -> UNNotificationAction {
            UNNotificationAction(
                identifier: id, title: isEnglish ? english : turkish, options: options,
                icon: UNNotificationActionIcon(systemImageName: icon)
            )
        }
        func category(_ id: String, _ actions: [UNNotificationAction]) -> UNNotificationCategory {
            UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], options: [])
        }
        let remind = action(NotificationAction.waterBack, "Remind them too", "Ona da su hatırlat", "drop")
        let drank = container.answerTitle(isEnglish: isEnglish)
        return [
            category("FRIEND_WATER", [action(NotificationAction.drank, drank, drank, "drop.fill"), remind]),
            category("FRIEND_SONG", [
                action(NotificationAction.listen, "Listen", "Dinle", "play.fill", [.foreground]),
                action(NotificationAction.like, "Like", "Beğen", "heart.fill"),
                action(NotificationAction.songBack, "Send my song", "Günün şarkımı gönder", "music.note")
            ]),
            category("FRIEND_REQUEST", [
                action(NotificationAction.accept, "Accept", "Kabul et", "checkmark"),
                action(NotificationAction.decline, "Decline", "Reddet", "xmark", [.destructive])
            ]),
            category("FRIEND_ACCEPT", [remind])
        ]
    }

    /// - Returns: false when the notification is not from a friend.
    func handles(_ userInfo: [AnyHashable: Any]) -> Bool { userInfo["social"] is String }

    func handleNotification(action: String, userInfo: [AnyHashable: Any]) async {
        guard let from = userInfo["from"] as? String else { return }
        start()
        let song = (userInfo["songTitle"] as? String).map {
            SongSuggestion(title: $0, artist: userInfo["songArtist"] as? String ?? "", message: "")
        }
        let person = SocialPerson(id: from, username: "", name: "")
        do {
            switch action {
            case NotificationAction.drank:
                RemindersManager.shared.logContainer()
            case NotificationAction.waterBack:
                try await remindWater(from)
            case NotificationAction.songBack:
                try await sendSong(todaySong, to: from)
            case NotificationAction.like:
                if let song, !FavoritesManager.shared.isFavorite(song) { FavoritesManager.shared.toggleFavorite(song) }
            case NotificationAction.accept:
                try await accept(person)
            case NotificationAction.decline:
                try await remove(person)
            case NotificationAction.listen:
                if let song {
                    await SongPlayback.open(song, on: MusicPlatform(profileValue: FirebaseManager.shared.userProfile?.platform))
                }
            case UNNotificationDefaultActionIdentifier:
                openRequests += 1
            default:
                break
            }
        } catch {
            // Nobody is looking at the app, so what did not work is said the same way.
            let content = UNMutableNotificationContent()
            content.title = "AuraTune"
            content.body = SocialError(error).message(isEnglish: isEnglish)
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "friend-action-failed", content: content, trigger: nil)
            )
        }
    }

    #if DEBUG
    private func showSamples() {
        func person(_ id: String, _ name: String, _ emoji: String? = nil) -> SocialPerson {
            SocialPerson(id: id, username: id, name: name, emoji: emoji)
        }
        func song(_ title: String, _ artist: String) -> SongSuggestion { SongSuggestion(title: title, artist: artist, message: "") }
        uid = nil
        card = person("deniz", "Deniz", "🦊")
        cardState = AuraDebugPreview.screen == "username" ? .missing : .ready
        friends = [person("ada_k", "Ada Kaya", "🎧"), person("mert", "Mert Demir", "🐼"), person("zeynep_s", "Zeynep Su", "🌸")]
        people = Dictionary(uniqueKeysWithValues: friends.map { ($0.id, $0) })
        incoming = [person("can34", "Can Arslan", "🚀")]
        outgoing = [person("elif", "Elif Yıldız")]
        shared = [
            "ada_k": SharedDay(glasses: 5, goal: 8, likes: [song("Bohemian Rhapsody", "Queen"), song("Gülpembe", "Barış Manço"), song("Clocks", "Coldplay")]),
            "mert": SharedDay(glasses: 8, goal: 8, likes: []),
            "zeynep_s": SharedDay(likes: [song("Yellow", "Coldplay")])
        ]
        nudges = [
            SocialNudge(id: "1", from: "ada_k", kind: .song, song: song("Clocks", "Coldplay"), date: Date().addingTimeInterval(-900)),
            SocialNudge(id: "2", from: "mert", kind: .water, date: Date().addingTimeInterval(-7200))
        ]
        friendshipDocs = [SocialFriendship(
            other: "zeynep_s", status: "accepted", isMine: true, acceptedAt: Date().addingTimeInterval(-90_000)
        )]
        blocks = [SocialBlock(id: "x", name: "Spam Hesap")]
        hasLoadedFriends = true
    }
    #endif
}
