//
//  ContentView.swift
//  AuraTune
//
//  Created by Erdinç Yılmaz on 23.04.2026.
//

import SwiftUI
import FirebaseAuth

struct ContentView: View {
    @EnvironmentObject var firebaseManager: FirebaseManager
    @StateObject private var languageManager = LanguageManager.shared
    @ObservedObject private var social = SocialManager.shared

    private var isDebugMainPreview: Bool {
        #if DEBUG
        return ["main", "username"].contains(AuraDebugPreview.screen)
        #else
        return false
        #endif
    }

    private var isDebugOnboardingPreview: Bool {
        #if DEBUG
        return AuraDebugPreview.screen == "onboarding"
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            if !firebaseManager.isInitialized {
                AuraSplashView(isEnglish: languageManager.currentLanguage == "en")
            } else if firebaseManager.userProfile == nil && isDebugOnboardingPreview {
                OnboardingView()
            } else if (firebaseManager.currentUser == nil || firebaseManager.currentUser?.isAnonymous == true)
                        && !(isDebugMainPreview && firebaseManager.userProfile != nil) {
                AuthView()
            } else if firebaseManager.userProfile != nil {
                // Friends find each other by username, so every account chooses one.
                switch social.cardState {
                case .loading:
                    AuraSplashView(isEnglish: languageManager.currentLanguage == "en")
                case .missing:
                    UsernameView()
                case .ready, .unknown:
                    MainTabView()
                }
            } else {
                // Setup is only for accounts that have no profile yet. While the profile
                // is on its way, or cannot be read, finishing setup would overwrite it.
                switch firebaseManager.profileLookup {
                case .loading:
                    AuraSplashView(isEnglish: languageManager.currentLanguage == "en")
                case .missing:
                    OnboardingView()
                case .failed:
                    ProfileUnavailableView(isEnglish: languageManager.currentLanguage == "en")
                }
            }
        }
        .environment(\.locale, Locale(identifier: languageManager.currentLanguage))
        .environmentObject(languageManager)
        .task {
            #if DEBUG
            if AuraDebugPreview.screen != nil {
                AuraDebugPreview.apply(to: firebaseManager)
                return
            }
            #endif
            await firebaseManager.initialize()
        }
    }
}

/// What is on screen while the session is restored.
struct AuraSplashView: View {
    let isEnglish: Bool

    var body: some View {
        ZStack {
            AuraBackdrop(palette: .sunrise, animated: true)
                .ignoresSafeArea()
            AuraLegibilityScrim()
                .ignoresSafeArea()

            VStack(spacing: 18) {
                AuraBrandMark(size: 92)

                VStack(spacing: 6) {
                    Text("AuraTune")
                        .font(.system(size: 36, weight: .bold, design: .serif))
                        .foregroundStyle(.white)

                    Text(isEnglish ? "One song for every morning" : "Her sabaha bir şarkı")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.84))
                }

                ProgressView()
                    .tint(.white)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 32)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEnglish ? "AuraTune is loading" : "AuraTune yükleniyor")
    }
}

/// Shown in place of the first-run setup when the saved profile could not be read.
struct ProfileUnavailableView: View {
    let isEnglish: Bool
    @EnvironmentObject private var firebaseManager: FirebaseManager

    var body: some View {
        // Scrolls only when large text or a phone held sideways needs it.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.auraCanvas.ignoresSafeArea())
    }

    private var content: some View {
        VStack(spacing: 4) {
            AuraEmptyStateView(
                systemImage: "wifi.exclamationmark",
                title: isEnglish ? "Your profile could not be loaded" : "Profilin yüklenemedi",
                message: isEnglish
                    ? "Check your connection and try again. Nothing you saved is lost."
                    : "Bağlantını kontrol edip tekrar dene. Kaydettiklerin duruyor.",
                palette: .sunrise,
                actionTitle: isEnglish ? "Try again" : "Tekrar dene",
                action: {
                    Task { await firebaseManager.fetchProfile() }
                }
            )

            Button(isEnglish ? "Log out" : "Çıkış yap") {
                try? firebaseManager.signOut()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.auraInkSoft)
            .frame(minHeight: AuraLayout.minTap)
        }
        .padding(AuraLayout.pagePadding)
        .auraColumn()
    }
}

#if DEBUG
/// Simulator-only shortcut for checking signed-in screens without an account.
/// Launch with `-AuraUIPreview main` (or `onboarding`) and, for another
/// streaming service, `-AuraUIPreviewPlatform "YouTube Music"`; compiled out of
/// Release.
enum AuraDebugPreview {
    static var screen: String? {
        UserDefaults.standard.string(forKey: "AuraUIPreview")
    }

    static func apply(to manager: FirebaseManager) {
        if screen != "onboarding" && screen != "auth" {
            manager.userProfile = Profile(
                name: "Deniz",
                wakeUpTime: Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: Date()) ?? Date(),
                genres: ["Pop", "Rock", "Indie", "Jazz", "Anatolian Rock"],
                platform: UserDefaults.standard.string(forKey: "AuraUIPreviewPlatform") ?? "Spotify",
                songLanguage: .random
            )
        }
        manager.isInitialized = true
    }
}
#endif

#Preview {
    ContentView()
        .environmentObject(FirebaseManager.shared)
        .environmentObject(FavoritesManager.shared)
}
