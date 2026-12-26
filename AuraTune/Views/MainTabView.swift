import SwiftUI
import UserNotifications

struct MainTabView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var remindersManager: RemindersManager
    @StateObject private var notificationManager = NotificationManager.shared
    @StateObject private var router = AppRouter()
    @ObservedObject private var social = SocialManager.shared
    @ObservedObject private var widgetNavigator = WidgetNavigator.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showNotificationBanner = false
    /// Where the floating tab bar begins and where the pages end, which is
    /// above the home indicator or, while typing, above the keyboard.
    @State private var bottomChromeTop: CGFloat = 0
    @State private var pageBottom: CGFloat = 0
    @State private var notificationAuthorizationStatus: UNAuthorizationStatus = .notDetermined

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    private var tabItems: [AuraTabItem] {
        [
            AuraTabItem(tab: .home, title: isEnglish ? "Home" : "Ana sayfa", icon: "house", selectedIcon: "house.fill"),
            AuraTabItem(tab: .discover, title: isEnglish ? "Discover" : "Keşfet", icon: "sparkles", selectedIcon: "sparkles"),
            AuraTabItem(tab: .reminders, title: isEnglish ? "Reminders" : "Hatırlatıcı", icon: "bell", selectedIcon: "bell.fill"),
            AuraTabItem(tab: .friends, title: isEnglish ? "Friends" : "Arkadaşlar", icon: "person.2", selectedIcon: "person.2.fill", badge: social.incoming.count),
            AuraTabItem(tab: .library, title: isEnglish ? "Library" : "Kütüphane", icon: "heart", selectedIcon: "heart.fill"),
            AuraTabItem(tab: .profile, title: isEnglish ? "Profile" : "Profil", icon: "person", selectedIcon: "person.fill")
        ]
    }

    /// How much of a page the tab bar covers: nothing once the keyboard has
    /// risen over it.
    private var coveredPageHeight: CGFloat {
        max(0, pageBottom - bottomChromeTop)
    }

    /// iOS puts every tab after the fourth behind a "More" page once there are
    /// six, so the last two share the fifth place.
    private var outerTab: Binding<AppRouter.Tab> {
        Binding(
            get: { router.selectedTab == .profile ? .library : router.selectedTab },
            set: { router.selectedTab = $0 }
        )
    }

    private func sharedPage<Page: View>(_ page: Page, _ tab: AppRouter.Tab) -> some View {
        let isShown = router.selectedTab == tab
        return tabPage(page)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }

    var body: some View {
        ZStack {
            Color.auraCanvas.ignoresSafeArea()

            Color.clear
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).maxY
                } action: { bottom in
                    // The first measurement is not a change to animate.
                    withAnimation(pageBottom == 0 ? nil : .easeOut(duration: 0.25)) {
                        pageBottom = bottom
                    }
                }

            TabView(selection: outerTab) {
                tabPage(HomeView())
                    .tag(AppRouter.Tab.home)

                tabPage(DiscoverView())
                    .tag(AppRouter.Tab.discover)

                tabPage(RemindersView())
                    .tag(AppRouter.Tab.reminders)

                tabPage(FriendsView())
                    .tag(AppRouter.Tab.friends)

                ZStack {
                    sharedPage(FavoritesView(), .library)
                    sharedPage(SettingsView(), .profile)
                }
                .toolbar(.hidden, for: .tabBar)
                .tag(AppRouter.Tab.library)
            }

            bottomChrome
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).minY
                } action: { top in
                    bottomChromeTop = top
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                // Stays put behind the keyboard instead of riding on top of it.
                .ignoresSafeArea(.keyboard, edges: .bottom)

            if let prompt = notificationManager.foregroundPrompt,
               prompt.origin == .notificationTap {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                    foregroundPromptCard(prompt)
                        // Over the dimmed page the frosted panel alone turns grey.
                        .background(
                            Color.auraCard,
                            in: RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous)
                        )
                        .padding(.horizontal, 18)
                        .auraColumn(maxWidth: 600)
                }
                .accessibilityAddTraits(.isModal)
                .transition(.opacity)
                .zIndex(1001)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: notificationManager.foregroundPrompt?.id)
        .sheet(item: $router.presentedSong) { song in
            SongDetailSheet(song: song)
        }
        .sheet(isPresented: $router.showsNotifications) { NotificationsView() }
        .environmentObject(router)
        .onAppear {
            checkNotificationPermission()
            notificationManager.refreshDailyMusicScheduleStatus()
            followWidgetLink()
        }
        .onChange(of: widgetNavigator.pending) { _, _ in followWidgetLink() }
        .onChange(of: router.selectedTab) { _, _ in
            // Library and Profile share a place, so neither disappears when the other shows.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        .onChange(of: social.openRequests, initial: true) { _, count in
            guard count > 0 else { return }
            router.openNotifications()
        }
        .onChange(of: notificationManager.foregroundPrompt?.id) { _, _ in
            // The prompt a tapped notification brings up belongs to this view,
            // so a sheet left open would cover it.
            if notificationManager.foregroundPrompt?.origin == .notificationTap {
                router.closeSheets()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                checkNotificationPermission()
            }
        }
        .onChange(of: languageManager.currentLanguage) { _, _ in
            if let profile = FirebaseManager.shared.userProfile {
                notificationManager.ensureDailyMusicNotification(for: profile)
            }
            remindersManager.refreshAllReminderSchedules()
        }
    }

    private func followWidgetLink() {
        guard let link = widgetNavigator.pending else { return }
        widgetNavigator.pending = nil

        if link == .water {
            router.openWater()
            return
        }
        router.selectedTab = .home
        // The song the widget was showing; without one, Home is already looking for it.
        guard let state = WidgetStore.daily, let shown = state.song(at: Date()) else { return }
        let song = SongSuggestion(title: shown.title, artist: shown.artist, message: shown.message)
        if link == .playDaily {
            Task { await SongPlayback.open(song, on: MusicPlatform(profileValue: state.platform)) }
        } else {
            router.show(song)
        }
    }

    /// Fits a page between the permission banner and the floating tab bar.
    /// Both are insets of the page itself: insets on the tab view do not reach
    /// the pages.
    private func tabPage<Page: View>(_ page: Page) -> some View {
        page
            .safeAreaInset(edge: .top, spacing: 0) {
                if showNotificationBanner {
                    notificationPermissionBanner
                        .padding(.horizontal, 14)
                        .padding(.top, 6)
                        .padding(.bottom, 8)
                        .auraColumn()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: coveredPageHeight)
                    .allowsHitTesting(false)
            }
            .toolbar(.hidden, for: .tabBar)
    }

    // MARK: - Bottom chrome

    private var bottomChrome: some View {
        VStack(spacing: 10) {
            if let prompt = notificationManager.foregroundPrompt,
               prompt.origin == .foregroundDelivery {
                foregroundPromptCard(prompt)
                    .padding(.horizontal, 14)
                    .auraColumn(maxWidth: 600)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            AuraFloatingTabBar(selection: $router.selectedTab, items: tabItems)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background { AuraBottomFade() }
    }

    // MARK: - Notification permission

    private func checkNotificationPermission() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "AuraStoreShots") { return }
        #endif
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notificationAuthorizationStatus = settings.authorizationStatus
                notificationManager.refreshDailyMusicScheduleStatus()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    showNotificationBanner = (settings.authorizationStatus == .denied || settings.authorizationStatus == .notDetermined)
                }
            }
        }
    }

    private var notificationPermissionBanner: some View {
        let isDenied = notificationAuthorizationStatus == .denied
        // Large text needs the width: the icon goes, and the button moves below.
        let isStacked = dynamicTypeSize >= .xxxLarge

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                if !isStacked {
                    AuraIconTile(
                        systemName: isDenied ? "bell.slash.fill" : "bell.badge.fill",
                        tint: isDenied ? .auraNegative : .auraAccent,
                        size: 40
                    )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(isDenied
                        ? (isEnglish ? "Notifications are off" : "Bildirimler kapalı")
                        : (isEnglish ? "Stay in rhythm" : "Ritmini kaçırma"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.auraInk)
                    Text(isDenied
                        ? (isEnglish ? "Enable alerts in Settings." : "Uyarıları Ayarlar'dan etkinleştir.")
                        : (isEnglish ? "Allow daily song and reminder alerts." : "Günlük şarkı ve hatırlatıcı uyarılarına izin ver."))
                        .font(.caption)
                        .foregroundStyle(Color.auraInkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                if !isStacked { permissionButton(isDenied: isDenied) }

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        showNotificationBanner = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.auraInkSoft)
                        .frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Dismiss" : "Kapat")
            }

            if isStacked { permissionButton(isDenied: isDenied) }
        }
        .padding(.leading, isStacked ? 16 : 12)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
        .auraFloatingPanel(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        // Any larger, and the banner takes the page's room on every tab.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func permissionButton(isDenied: Bool) -> some View {
        Button(action: handleNotificationPermissionAction) {
            Text(isDenied
                ? (isEnglish ? "Settings" : "Ayarlar")
                : (isEnglish ? "Allow" : "İzin ver"))
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(.auraSunrise, in: Capsule())
                .frame(minHeight: AuraLayout.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.94))
    }

    private func handleNotificationPermissionAction() {
        if notificationAuthorizationStatus == .notDetermined {
            notificationManager.requestAuthorization { granted in
                withAnimation(.easeOut(duration: 0.2)) {
                    showNotificationBanner = !granted
                }
                checkNotificationPermission()
            }
            return
        }

        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Reminder prompt

    /// The amount on a line of its own: the button is only half as wide as the card.
    private var waterAnswer: String {
        RemindersManager.shared.waterSettings.container
            .answerTitle(isEnglish: isEnglish)
            .replacingOccurrences(of: " · ", with: "\n")
    }

    private func foregroundPromptCard(_ prompt: NotificationManager.ForegroundPrompt) -> some View {
        let isWater = prompt.type == .water
        let tint: Color = isWater ? .auraWater : .auraMedicine

        // Side by side while the labels fit, stacked once large text needs the
        // width. A phone held sideways has the width but not the height.
        let actions = dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                AuraIconTile(systemName: isWater ? "drop.fill" : "pills.fill", tint: tint, size: 42)

                Text(prompt.title)
                    .font(.headline)
                    .foregroundStyle(Color.auraInk)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 0)

                Button {
                    notificationManager.dismissForegroundPrompt()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.auraInkSoft)
                        .frame(width: 30, height: 30)
                        .background(Color.auraFill, in: Circle())
                        .frame(width: AuraLayout.minTap, height: AuraLayout.minTap, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Dismiss" : "Kapat")
            }

            // Across the whole card: reminder texts can run to a few sentences.
            Text(prompt.body)
                .font(.subheadline)
                .foregroundStyle(Color.auraInkSoft)
                .lineLimit(6)
                .fixedSize(horizontal: false, vertical: true)

            actions {
                if isWater {
                    Button(waterAnswer) {
                        notificationManager.handleForegroundWaterDrunk()
                    }
                    .buttonStyle(AuraPrimaryButtonStyle(tint: .auraWater, height: 46))
                    .accessibilityLabel(waterAnswer.replacingOccurrences(of: "\n", with: ", "))

                    Button(isEnglish ? "In 15 min" : "15 dk sonra") {
                        notificationManager.snoozeForegroundWaterReminder()
                    }
                    .buttonStyle(AuraSecondaryButtonStyle(tint: .auraWater, height: 46))
                } else {
                    Button(isEnglish ? "I took it" : "Aldım") {
                        notificationManager.handleForegroundMedicineAction(tookMedicine: true)
                    }
                    .buttonStyle(AuraPrimaryButtonStyle(tint: .auraMedicine, height: 46))

                    Button(isEnglish ? "Skip" : "Atladım") {
                        notificationManager.handleForegroundMedicineAction(tookMedicine: false)
                    }
                    .buttonStyle(AuraSecondaryButtonStyle(tint: .auraNegative, height: 46))
                }
            }
        }
        .padding(16)
        .auraFloatingPanel(in: RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous))
        // The card cannot scroll: any larger, and it leaves a small screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
    }
}
