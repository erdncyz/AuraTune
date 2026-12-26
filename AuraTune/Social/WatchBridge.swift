import Combine
import Foundation
import WatchConnectivity

/// Keeps the watch app up to date and carries out what is tapped there. The watch
/// has no account of its own; its messages wake this app in the background.
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()

    private var subscriptions: Set<AnyCancellable> = []
    private var lastSent: WatchState?

    func start() {
        guard WCSession.isSupported(), subscriptions.isEmpty else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()

        let social = SocialManager.shared
        social.$friends.map { _ in () }
            .merge(with: social.$shared.map { _ in () })
            .merge(with: social.$card.map { _ in () })
            .merge(with: social.$homeSong.map { _ in () })
            .merge(with: RemindersManager.shared.$waterSettings.map { _ in () })
            .merge(with: LanguageManager.shared.objectWillChange.map { _ in () })
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] in self?.sendState() }
            .store(in: &subscriptions)
    }

    private var state: WatchState {
        let social = SocialManager.shared
        let water = RemindersManager.shared.waterSettings
        let container = water.container
        let isToday = Calendar.current.isDateInToday(water.lastLogDate)
        let isEnglish = LanguageManager.shared.currentLanguage == "en"
        return WatchState(
            isEnglish: isEnglish,
            isSignedIn: social.card != nil,
            glasses: isToday ? water.glassesToday : 0,
            goal: water.dailyGoalGlasses,
            day: Calendar.current.startOfDay(for: Date()),
            bottle: container.isPlainGlass ? nil : .init(
                amount: container.amountText(isEnglish: isEnglish),
                logTitle: container.logTitle(isEnglish: isEnglish),
                millilitres: container.millilitres,
                drunk: isToday ? water.millilitresToday : 0,
                goal: water.dailyGoalMillilitres,
                maximum: water.maximumMillilitres
            ),
            song: social.todaySong.map { .init(title: $0.title, artist: $0.artist) },
            friends: social.friends.prefix(50).map { friend in
                let day = social.shared[friend.id]
                return .init(
                    id: friend.id, name: friend.name, emoji: friend.emoji, glasses: day?.glasses, goal: day?.goal,
                    latestLike: day?.likes?.first.map { "\($0.title) · \($0.artist)" }
                )
            }
        )
    }

    private func sendState() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        let state = state
        guard state != lastSent else { return }
        if (try? session.updateApplicationContext(WatchCoding.pack(state))) != nil { lastSent = state }
    }

    private func run(_ command: WatchCommand) async -> WatchReply {
        let isEnglish = LanguageManager.shared.currentLanguage == "en"
        let social = SocialManager.shared
        social.start()
        do {
            switch command.kind {
            case .logGlass:
                RemindersManager.shared.logWater(command.millilitres ?? WaterContainer.glassMillilitres)
                sendState()
                return WatchReply(isDone: true, message: isEnglish ? "Logged" : "Kaydedildi")
            case .remindWater:
                try await social.remindWater(command.friend ?? "")
            case .sendSong:
                try await social.sendSong(social.todaySong, to: command.friend ?? "")
            }
            return WatchReply(isDone: true, message: isEnglish ? "Sent" : "Gönderildi")
        } catch {
            return WatchReply(isDone: false, message: SocialError(error).message(isEnglish: isEnglish))
        }
    }

    // MARK: - WCSessionDelegate, called off the main thread

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.sendState() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.lastSent = nil
            self.sendState()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let command = WatchCoding.unpack(WatchCommand.self, from: message) else { return replyHandler([:]) }
        Task { @MainActor in
            replyHandler(WatchCoding.pack(await self.run(command)))
        }
    }

    /// Water logged while the iPhone was out of reach.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let command = WatchCoding.unpack(WatchCommand.self, from: userInfo),
              Calendar.current.isDateInToday(command.sentAt) else { return }
        Task { @MainActor in _ = await self.run(command) }
    }
}
