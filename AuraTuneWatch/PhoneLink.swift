import Combine
import Foundation
import WatchConnectivity
import WatchKit

/// The iPhone app does the work; this shows its latest state and passes on taps.
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneLink()

    @Published private(set) var state = WatchState()
    @Published private(set) var isBusy = false
    @Published var reply: WatchReply?

    var glassesToday: Int { Calendar.current.isDateInToday(state.day) ? state.glasses : 0 }

    /// Nil when glasses are counted. A new day starts empty before the iPhone says so.
    var bottleToday: WatchState.Bottle? {
        guard var bottle = state.bottle else { return nil }
        if !Calendar.current.isDateInToday(state.day) { bottle.drunk = 0 }
        return bottle
    }

    private override init() {
        super.init()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "AuraWatchPreview") {
            state = WatchState(
                isSignedIn: true, glasses: 6, goal: 8, day: Date(),
                bottle: UserDefaults.standard.bool(forKey: "AuraWatchPreviewGlass") ? nil : .init(
                    amount: "750 ml", logTitle: "Mataramı bitirdim · 750 ml",
                    millilitres: 750, drunk: 1500, goal: 2000, maximum: 3500
                ),
                song: .init(title: "Clocks", artist: "Coldplay"),
                friends: [
                    .init(id: "1", name: "Ada Kaya", emoji: "🎧", glasses: 5, goal: 8, latestLike: "Gülpembe · Barış Manço"),
                    .init(id: "2", name: "Mert Demir", emoji: "🐼", glasses: 8, goal: 8), .init(id: "3", name: "Zeynep Su")
                ]
            )
            return
        }
        #endif
        if let data = UserDefaults.standard.data(forKey: "state"),
           let saved = try? JSONDecoder().decode(WatchState.self, from: data) { state = saved }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ kind: WatchCommand.Kind, to friend: String? = nil) {
        guard !isBusy else { return }
        let bottle = kind == .logGlass ? bottleToday : nil
        let command = WatchCoding.pack(WatchCommand(kind: kind, friend: friend, millilitres: bottle?.millilitres))
        let session = WCSession.default
        if kind == .logGlass {
            // Counted at once, and delivered later if the iPhone is away.
            if !Calendar.current.isDateInToday(state.day) { state.glasses = 0; state.day = Date() }
            if var bottle {
                bottle.drunk += bottle.millilitres
                state.bottle = bottle
            } else {
                state.glasses += 1
            }
            guard session.isReachable else {
                session.transferUserInfo(command)
                WKInterfaceDevice.current().play(.success)
                return
            }
        }
        isBusy = true
        session.sendMessage(command) { message in
            let reply = WatchCoding.unpack(WatchReply.self, from: message)
            Task { @MainActor in self.finish(reply, kind: kind, command: command) }
        } errorHandler: { _ in
            Task { @MainActor in self.finish(nil, kind: kind, command: command) }
        }
    }

    private func finish(_ reply: WatchReply?, kind: WatchCommand.Kind, command: [String: Any]) {
        isBusy = false
        if kind == .logGlass {
            if reply == nil { WCSession.default.transferUserInfo(command) }
            WKInterfaceDevice.current().play(.success)
            return
        }
        let shown = reply ?? WatchReply(
            isDone: false, message: state.isEnglish ? "iPhone is out of reach." : "iPhone'a ulaşılamıyor."
        )
        WKInterfaceDevice.current().play(shown.isDone ? .success : .failure)
        self.reply = shown
    }

    private func receive(_ context: [String: Any]) {
        guard let new = WatchCoding.unpack(WatchState.self, from: context) else { return }
        state = new
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "state")
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in self.receive(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.receive(applicationContext) }
    }
}
