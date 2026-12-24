import FirebaseAuth
import FirebaseMessaging
import UIKit
import UserNotifications

/// Tells the push server which devices belong to this account, and which event to deliver.
/// The server (push-server/) checks every event against Firestore before it sends.
final class PushService: NSObject, MessagingDelegate {
    static let shared = PushService()

    private let server = URL(string: "https://auratune-push.erdncyz.workers.dev")!

    func start() {
        Messaging.messaging().delegate = self
        registerIfAllowed()
    }

    /// Asks Apple for a push address once notifications are allowed.
    func registerIfAllowed() {
        guard AuraRuntime.isSignedIn else { return }
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
            UIApplication.shared.registerForRemoteNotifications()
            await uploadToken()
        }
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in await self.uploadToken() }
    }

    /// Registering again here would ask Apple again, without end.
    func deviceTokenArrived() {
        Task { await uploadToken() }
    }

    private func uploadToken() async {
        guard let user = Auth.auth().currentUser, !user.isAnonymous,
              Messaging.messaging().apnsToken != nil,
              let token = try? await Messaging.messaging().token() else { return }
        _ = try? await post("devices", ["token": token, "lang": LanguageManager.shared.currentLanguage], as: user)
    }

    /// The device stops receiving this account's pushes, also when the server is out of reach.
    func signOut(_ user: User) {
        let token = Messaging.messaging().fcmToken
        Task {
            if let token { _ = try? await post("devices/remove", ["token": token], as: user) }
            try? await Messaging.messaging().deleteToken()
        }
    }

    func forgetAccount(_ user: User) async throws {
        try await post("devices/remove", ["all": true], as: user)
        try? await Messaging.messaging().deleteToken()
    }

    enum Event: String {
        case nudge, request, accept
    }

    /// The event is already saved and shows in the friend's app; the push is on top of that.
    func announce(_ event: Event, id: String) async {
        guard let user = Auth.auth().currentUser else { return }
        for attempt in 0..<2 {
            do {
                try await post("notify", ["type": event.rawValue, "id": id], as: user)
                return
            } catch {
                print("Push attempt \(attempt + 1) failed: \(error)")
            }
        }
    }

    private func post(_ path: String, _ body: [String: Any], as user: User) async throws {
        #if DEBUG
        // The live server knows nothing of local test accounts.
        if UserDefaults.standard.bool(forKey: "AuraEmulators") { return }
        #endif
        var request = URLRequest(url: server.appendingPathComponent(path), timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("Bearer \(try await user.getIDToken())", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    }
}

enum AuraRuntime {
    static var isSignedIn: Bool {
        Auth.auth().currentUser.map { !$0.isAnonymous } ?? false
    }
}

final class AuraAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        PushService.shared.start()
        SocialManager.shared.start()
        WatchBridge.shared.start()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        PushService.shared.deviceTokenArrived()
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Remote notifications unavailable: \(error)")
    }
}
