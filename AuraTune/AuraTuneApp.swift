//
//  AuraTuneApp.swift
//  AuraTune
//
//  Created by Erdinç Yılmaz on 23.04.2026.
//

import SwiftUI
import UIKit
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore

@main
struct AuraTuneApp: App {
    @UIApplicationDelegateAdaptor(AuraAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var favoritesManager = FavoritesManager.shared
    @StateObject private var historyManager = HistoryManager.shared
    @StateObject private var remindersManager = RemindersManager.shared
    @AppStorage(AuraAppearance.storageKey) private var appearance = AuraAppearance.system.rawValue
    
    init() {
        // Configure Firebase
        FirebaseApp.configure()
        #if DEBUG
        // `-AuraEmulators YES`: test accounts on this Mac instead of the real database.
        if UserDefaults.standard.bool(forKey: "AuraEmulators") {
            Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9098)
            let settings = FirestoreSettings()
            settings.host = "127.0.0.1:8791"
            settings.isSSLEnabled = false
            settings.cacheSettings = MemoryCacheSettings()
            Firestore.firestore().settings = settings
        }
        #endif
        _ = NotificationManager.shared
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(FirebaseManager.shared)
                .environmentObject(favoritesManager)
                .environmentObject(historyManager)
                .environmentObject(remindersManager)
                .tint(.auraAccent)
                .onOpenURL { WidgetNavigator.shared.open($0) }
                .preferredColorScheme(AuraAppearance(rawValue: appearance)?.colorScheme)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active || phase == .background {
                        remindersManager.refreshAllReminderSchedules()
                        if phase == .active {
                            remindersManager.syncWithCloud()
                            PushService.shared.registerIfAllowed()
                            Task { await SocialManager.shared.refresh() }
                        }
                        if let profile = FirebaseManager.shared.userProfile {
                            NotificationManager.shared.ensureDailyMusicNotification(for: profile)
                        }
                    }
                }
        }
    }
}
