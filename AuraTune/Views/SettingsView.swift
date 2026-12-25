import SwiftUI
import UIKit
import FirebaseAuth

struct SettingsView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject var firebaseManager: FirebaseManager
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var favoritesManager: FavoritesManager
    @EnvironmentObject var historyManager: HistoryManager
    @StateObject private var viewModel = SettingsViewModel()
    @ObservedObject private var social = SocialManager.shared
    @StateObject private var notificationManager = NotificationManager.shared
    @AppStorage(AuraAppearance.storageKey) private var appearance = AuraAppearance.system.rawValue
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isNameFocused: Bool
    @State private var showSavedToast = false
    @State private var showAbout = false
    @State private var showsAvatarPicker = false
    @State private var accountError: AccountError?
    @State private var hasSaveFailed = false
    @State private var showDeleteConfirmation = false
    @State private var deletePassword = ""
    @State private var isDeletingAccount = false
    @State private var notificationTestMessage: String?

    private static let selectionAnimation = Animation.spring(response: 0.3, dampingFraction: 0.8)
    private static let chromeAnimation = Animation.spring(response: 0.36, dampingFraction: 0.84)

    /// Cards whose rows are buttons are padded less than usual and inset their
    /// rows by the rest, so a press has room to show and content still starts
    /// at the standard 20 pt.
    private static let rowCardPadding: CGFloat = 14
    private static let rowInset: CGFloat = 6

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }

    private var trimmedName: String {
        viewModel.userName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var accountEmail: String? {
        guard let email = firebaseManager.currentUser?.email, !email.isEmpty else { return nil }
        return email
    }

    /// Saving needs a name, and a save never starts twice.
    private var canSave: Bool {
        !trimmedName.isEmpty && !viewModel.isSaving
    }

    private var savedMessage: String {
        isEnglish ? "Changes saved" : "Değişiklikler kaydedildi"
    }

    private var nameRequiredMessage: String {
        isEnglish ? "Add your name to save." : "Kaydetmek için adını yaz."
    }

    var body: some View {
        page
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ZStack {
                    if viewModel.hasChanges {
                        saveDock
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(Self.chromeAnimation, value: viewModel.hasChanges)
            }
            .overlay(alignment: .top) {
                if showSavedToast {
                    AuraToast(systemImage: "checkmark.circle.fill", text: savedMessage)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            // While the name is being typed the page makes room for the dock at
            // once and only the dock slides, so the field can scroll clear of it.
            .animation(isNameFocused ? nil : Self.chromeAnimation, value: viewModel.hasChanges)
            // Nothing is left to save, so the failure must not greet the next edit.
            .onChange(of: viewModel.hasChanges) { _, hasChanges in
                if !hasChanges { hasSaveFailed = false }
            }
            .animation(Self.chromeAnimation, value: showSavedToast)
            .animation(.easeOut(duration: 0.22), value: errorsShown)
            .onChange(of: viewModel.userName) { _, _ in viewModel.checkChanges() }
            .onChange(of: viewModel.wakeUpTime) { _, _ in viewModel.checkChanges() }
            .onChange(of: viewModel.selectedGenres) { _, _ in viewModel.checkChanges() }
            .onChange(of: viewModel.selectedPlatform) { _, _ in viewModel.checkChanges() }
            .onChange(of: viewModel.selectedSongLanguage) { _, _ in viewModel.checkChanges() }
            .sheet(isPresented: $showsAvatarPicker) { AvatarPickerView() }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
            .onAppear(perform: refresh)
            .onChange(of: router.selectedTab) { _, tab in
                if tab == .profile { refresh() }
            }
            .alert(isEnglish ? "Delete account?" : "Hesap silinsin mi?", isPresented: $showDeleteConfirmation) {
                if firebaseManager.socialProvider == nil {
                    SecureField(isEnglish ? "Password" : "Şifre", text: $deletePassword)
                        .textContentType(.password)
                }
                Button(isEnglish ? "Cancel" : "Vazgeç", role: .cancel) {}
                Button(isEnglish ? "Delete" : "Sil", role: .destructive) {
                    deleteAccount()
                }
            } message: {
                Text(deleteMessage)
            }
    }

    private var page: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Account" : "Hesap",
            title: isEnglish ? "Profile" : "Profil",
            palette: .sunrise
        ) {
            profileHero
            appearanceSection
            languageSection
            personalSection
            SocialSettingsSection(isEnglish: isEnglish)
            notificationSection
            genreSection
            platformSection
            aboutSection
            accountSection
        }
    }

    // MARK: - Hero

    private var profileHero: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                Button { showsAvatarPicker = true } label: {
                    avatar.overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil.circle.fill")
                            .font(.system(size: 22))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color(white: 0.1), .white)
                    }
                }
                .buttonStyle(AuraPressStyle(scale: 0.94))
                .accessibilityLabel(isEnglish ? "Change profile picture" : "Profil resmini değiştir")

                VStack(alignment: .leading, spacing: 4) {
                    // Follows the name field as it is typed, as the header always has.
                    Text(trimmedName.isEmpty ? "AuraTune" : trimmedName)
                        .font(.auraTitle1)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    if let accountEmail {
                        Text(accountEmail)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .accessibilityElement(children: .combine)

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(height: 1)
                .accessibilityHidden(true)

            // Below each other at accessibility sizes: a third of the card is too narrow.
            let statLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            statLayout {
                heroStat(
                    value: "\(viewModel.selectedGenres.count)",
                    label: isEnglish ? "Genres" : "Tür",
                    systemImage: "music.note.list"
                )
                heroStat(
                    value: "\(favoritesManager.favorites.count)",
                    label: isEnglish ? "Liked" : "Beğeni",
                    systemImage: "heart.fill"
                )
                heroStat(
                    value: "\(historyManager.history.count)",
                    label: isEnglish ? "History" : "Geçmiş",
                    systemImage: "clock.arrow.circlepath"
                )
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                AuraBackdrop(palette: .sunrise, animated: true)
                AuraLegibilityScrim()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 24, y: 14)
        .environment(\.colorScheme, .dark)
    }

    private var avatar: some View {
        let side: CGFloat = 68

        return ZStack {
            Circle()
                .fill(Color.white.opacity(0.18))

            if let emoji = social.card?.emoji {
                Text(emoji).font(.system(size: side * 0.56))
            } else if let initial = nameInitial {
                Text(initial)
                    .font(.system(size: side * 0.44, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.38, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .overlay {
            Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }

    private var nameInitial: String? {
        guard let first = trimmedName.first else { return nil }
        return String(first).uppercased(with: Locale(identifier: languageManager.currentLanguage))
    }

    private func heroStat(value: String, label: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.auraNumeral(.title2))
                .foregroundStyle(.white)
                .contentTransition(.numericText())

            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
                Text(label)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(.white.opacity(0.82))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Appearance" : "Görünüm",
                subtitle: isEnglish ? "Light, dark, or matching your device" : "Açık, koyu ya da cihazınla aynı"
            )

            // Applies at once through the app's own storage; not part of the save dock.
            AuraSegmentedControl(selection: $appearance, segments: appearanceSegments)
                .auraCard()
        }
    }

    private var appearanceSegments: [AuraSegment<String>] {
        AuraAppearance.allCases.map { (option: AuraAppearance) -> AuraSegment<String> in
            AuraSegment(
                value: option.rawValue,
                title: option.title(isEnglish: isEnglish),
                systemImage: appearanceIcon(option)
            )
        }
    }

    private func appearanceIcon(_ option: AuraAppearance) -> String {
        switch option {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    // MARK: - Language

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Language preferences" : "Dil tercihleri",
                subtitle: isEnglish ? "For the interface and recommendations" : "Arayüz ve öneriler için"
            )

            VStack(alignment: .leading, spacing: 0) {
                field(
                    isEnglish ? "App language" : "Uygulama dili",
                    hint: isEnglish ? "Applies immediately" : "Anında uygulanır"
                ) {
                    AuraSegmentedControl(
                        selection: $languageManager.currentLanguage,
                        segments: appLanguageSegments
                    )
                }

                AuraDivider()
                    .padding(.vertical, 16)

                field(isEnglish ? "Song language" : "Şarkı dili") {
                    AuraSegmentedControl(
                        selection: $viewModel.selectedSongLanguage,
                        segments: songLanguageSegments
                    )
                }
            }
            .auraCard()
        }
    }

    private var appLanguageSegments: [AuraSegment<String>] {
        [
            AuraSegment(value: "tr", title: "TR"),
            AuraSegment(value: "en", title: "EN")
        ]
    }

    private var songLanguageSegments: [AuraSegment<SongLanguagePreference>] {
        SongLanguagePreference.allCases.map { (option: SongLanguagePreference) -> AuraSegment<SongLanguagePreference> in
            AuraSegment(value: option, title: option.title(isEnglish: isEnglish))
        }
    }

    /// A caption, an optional note beside it, and the control they describe.
    private func field<Control: View>(
        _ label: String,
        hint: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                AuraFieldLabel(text: label)

                Spacer(minLength: 0)

                if let hint {
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(Color.auraInkFaint)
                }
            }
            .accessibilityElement(children: .combine)

            control()
        }
    }

    // MARK: - Personal details

    private var personalSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Personal details" : "Kişisel bilgiler",
                subtitle: isEnglish
                    ? "Used to tailor your daily experience"
                    : "Günlük deneyimini kişiselleştirmek için"
            )

            VStack(alignment: .leading, spacing: 0) {
                nameField

                AuraDivider()
                    .padding(.vertical, 16)

                wakeUpRow
            }
            .auraCard()
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 10) {
            field(isEnglish ? "Your name" : "Adın") {
                HStack(spacing: 10) {
                    Image(systemName: "person")
                        .foregroundStyle(isNameFocused ? Color.auraAccent : Color.auraInkFaint)
                        .frame(width: 20)
                        .accessibilityHidden(true)

                    TextField(
                        namePrompt,
                        text: $viewModel.userName,
                        prompt: Text(namePrompt).foregroundStyle(Color.auraInkFaint)
                    )
                    .focused($isNameFocused)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .onSubmit { isNameFocused = false }
                    .accessibilityLabel(isEnglish ? "Your name" : "Adın")
                }
                .auraInput(isFocused: isNameFocused)
                // The whole field focuses, not only the text inside it.
                .contentShape(Rectangle())
                .onTapGesture { isNameFocused = true }
            }

            // Says why saving is unavailable instead of leaving a dead button.
            if trimmedName.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Color.auraCaution)
                        .accessibilityHidden(true)
                    Text(nameRequiredMessage)
                        .foregroundStyle(Color.auraInkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: trimmedName.isEmpty)
    }

    private var namePrompt: String {
        isEnglish ? "e.g. Alex" : "Örn: Aysu"
    }

    private var wakeUpRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "Wake-up time" : "Uyanma saati")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.auraInk)
                Text(isEnglish ? "Daily recommendation time" : "Günlük öneri saati")
                    .font(.footnote)
                    .foregroundStyle(Color.auraInkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            DatePicker(
                isEnglish ? "Wake-up time" : "Uyanma saati",
                selection: $viewModel.wakeUpTime,
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
        }
        .frame(minHeight: AuraLayout.minTap)
    }

    // MARK: - Daily music notification

    private var notificationSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Daily music notification" : "Günlük müzik bildirimi",
                subtitle: String(
                    format: isEnglish ? "Every day at %@" : "Her gün saat %@",
                    notificationTimeText
                )
            )

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    AuraIconTile(systemName: notificationStatusIcon, tint: notificationStatusColor, size: 44)
                        .contentTransition(.symbolEffect(.replace))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(notificationStatusTitle)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.auraInk)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(notificationStatusDetail)
                            .font(.subheadline)
                            .foregroundStyle(Color.auraInkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)

                notificationAction

                if let notificationTestMessage {
                    notificationFeedback(notificationTestMessage)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .auraCard()
            // The title is different in every state, so it doubles as the animation key.
            .animation(.easeInOut(duration: 0.25), value: notificationStatusTitle)
            .animation(.easeOut(duration: 0.2), value: notificationTestMessage)
        }
    }

    @ViewBuilder private var notificationAction: some View {
        if isDailyMusicScheduleCurrent {
            Button(action: sendTestNotification) {
                Label(
                    isEnglish ? "Send test in 5 seconds" : "5 saniye içinde test gönder",
                    systemImage: "paperplane.fill"
                )
            }
            .buttonStyle(AuraSecondaryButtonStyle(height: 46))
        } else if notificationManager.dailyMusicScheduleStatus == .scheduled {
            Button(action: saveChanges) {
                Label(
                    isEnglish ? "Save new notification time" : "Yeni bildirim saatini kaydet",
                    systemImage: "clock.badge.checkmark.fill"
                )
            }
            .buttonStyle(AuraSecondaryButtonStyle(tint: .auraCaution, height: 46))
            .disabled(!canSave)
        } else {
            Button(action: repairDailyMusicNotification) {
                Label(
                    isEnglish ? "Enable and repair" : "Etkinleştir ve düzelt",
                    systemImage: "wrench.and.screwdriver.fill"
                )
            }
            .buttonStyle(AuraSecondaryButtonStyle(height: 46))
        }
    }

    private func notificationFeedback(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(notificationStatusColor)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(Color.auraInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var notificationTimeText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: languageManager.currentLanguage)
        formatter.timeStyle = .short
        return formatter.string(from: scheduledNotificationDate ?? viewModel.wakeUpTime)
    }

    private var scheduledNotificationDate: Date? {
        guard let scheduled = notificationManager.dailyMusicScheduledComponents,
              let hour = scheduled.hour,
              let minute = scheduled.minute else { return nil }
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date())
    }

    private var isDailyMusicScheduleCurrent: Bool {
        guard notificationManager.dailyMusicScheduleStatus == .scheduled,
              let scheduled = notificationManager.dailyMusicScheduledComponents else { return false }
        let draft = Calendar.current.dateComponents([.hour, .minute], from: viewModel.wakeUpTime)
        return scheduled.hour == draft.hour && scheduled.minute == draft.minute
    }

    private var notificationStatusTitle: String {
        switch notificationManager.dailyMusicScheduleStatus {
        case .checking:
            return isEnglish ? "Checking schedule" : "Plan kontrol ediliyor"
        case .scheduled:
            return isDailyMusicScheduleCurrent
                ? (isEnglish ? "Daily schedule is active" : "Günlük plan aktif")
                : (isEnglish ? "New time is not saved" : "Yeni saat henüz kaydedilmedi")
        case .permissionRequired:
            return isEnglish ? "Notification permission required" : "Bildirim izni gerekli"
        case .missing:
            return isEnglish ? "Daily schedule is missing" : "Günlük plan eksik"
        case .failed:
            return isEnglish ? "Schedule could not be created" : "Plan oluşturulamadı"
        }
    }

    private var notificationStatusDetail: String {
        switch notificationManager.dailyMusicScheduleStatus {
        case .scheduled:
            return isDailyMusicScheduleCurrent
                ? (isEnglish
                    ? "AuraTune has your upcoming daily song notifications ready."
                    : "AuraTune yaklaşan günlük şarkı bildirimlerini hazır tutuyor.")
                : (isEnglish
                    ? "Save changes to move the active notification to the new time."
                    : "Aktif bildirimi yeni saate taşımak için değişiklikleri kaydet.")
        case .permissionRequired:
            return isEnglish
                ? "Allow alerts so the daily song can reach you."
                : "Günün şarkısının ulaşması için bildirimlere izin ver."
        case .checking:
            return isEnglish ? "Reading the system notification plan." : "Sistem bildirim planı okunuyor."
        case .missing, .failed:
            return isEnglish
                ? "Repair the schedule without losing your latest song."
                : "Son şarkını kaybetmeden planı yeniden kur."
        }
    }

    private var notificationStatusIcon: String {
        switch notificationManager.dailyMusicScheduleStatus {
        case .scheduled: return isDailyMusicScheduleCurrent ? "checkmark.circle.fill" : "clock.badge.exclamationmark.fill"
        case .checking: return "clock.fill"
        case .permissionRequired: return "bell.slash.fill"
        case .missing, .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var notificationStatusColor: Color {
        switch notificationManager.dailyMusicScheduleStatus {
        case .scheduled: return isDailyMusicScheduleCurrent ? .auraPositive : .auraCaution
        case .checking: return .auraSky
        case .permissionRequired, .missing, .failed: return .auraNegative
        }
    }

    private var draftProfile: Profile {
        Profile(
            name: viewModel.userName,
            wakeUpTime: viewModel.wakeUpTime,
            genres: Array(viewModel.selectedGenres),
            platform: viewModel.selectedPlatform,
            songLanguage: viewModel.selectedSongLanguage
        )
    }

    // MARK: - Genres

    private var isGenreLimitReached: Bool {
        viewModel.selectedGenres.count >= Profile.maxGenreSelection
    }

    private var genreSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Favorite genres" : "Sevdiğin türler",
                subtitle: isEnglish
                    ? "Your recommendations are shaped by these"
                    : "Önerilerin bu türlere göre seçilir"
            ) {
                genreCounter
            }

            VStack(alignment: .leading, spacing: 16) {
                AuraFlowLayout(spacing: 8) {
                    ForEach(viewModel.availableGenres, id: \.self) { (genre: String) in
                        genreChip(genre)
                    }
                }

                // Below the chips, so appearing never moves them under the finger.
                if isGenreLimitReached {
                    AuraBanner(kind: .info, message: genreLimitMessage)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .auraCard()
        }
    }

    private var genreCounter: some View {
        let count = viewModel.selectedGenres.count
        let limit = Profile.maxGenreSelection
        let spokenCount: String = isEnglish
            ? "Selected \(count) of \(limit)"
            : "\(limit) türden \(count) seçildi"

        return AuraBadge(
            text: "\(count)/\(limit)",
            tint: isGenreLimitReached ? Color.auraAccentText : Color.auraInkSoft
        )
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenCount)
    }

    private func genreChip(_ genre: String) -> some View {
        let isSelected = viewModel.selectedGenres.contains(genre)
        let isLocked = isGenreLimitReached && !isSelected

        // The plus is as wide as the checkmark that replaces it, so selecting
        // a chip never reflows the rows.
        return AuraChip(
            title: languageManager.localized(genre),
            systemImage: "plus",
            isSelected: isSelected
        ) {
            toggleGenre(genre)
        }
        .disabled(isLocked)
        .opacity(isLocked ? 0.4 : 1)
    }

    private var genreLimitMessage: String {
        isEnglish
            ? "You can pick up to \(Profile.maxGenreSelection) genres. Remove one to add another."
            : "En fazla \(Profile.maxGenreSelection) tür seçebilirsin. Yenisini eklemek için önce birini kaldır."
    }

    // MARK: - Listening service

    private var platformSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Listening service" : "Müzik uygulaması",
                subtitle: isEnglish
                    ? "Songs open directly in this app"
                    : "Şarkılar doğrudan bu uygulamada açılır"
            )

            VStack(spacing: 0) {
                ForEach(Array(viewModel.availablePlatforms.enumerated()), id: \.element) { index, value in
                    platformRow(value)

                    if index < viewModel.availablePlatforms.count - 1 {
                        rowDivider
                    }
                }
            }
            .auraCard(padding: Self.rowCardPadding)
        }
    }

    /// `value` is the string the profile stores; `MusicPlatform` only dresses it.
    private func platformRow(_ value: String) -> some View {
        let platform = MusicPlatform(profileValue: value)
        let isSelected = viewModel.selectedPlatform == value

        return Button {
            selectPlatform(value)
        } label: {
            AuraSettingRow(systemImage: platform.icon, tint: platform.tint, title: platform.name) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.auraAccent : Color.auraInk.opacity(0.2))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .padding(Self.rowInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.985))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Starts under the row titles: past the inset, the 38 pt icon tile and its 14 pt gap.
    private var rowDivider: some View {
        AuraDivider(leading: Self.rowInset + 52)
            .padding(.trailing, Self.rowInset)
    }

    // MARK: - About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(title: isEnglish ? "App" : "Uygulama")

            Button {
                showAbout = true
            } label: {
                AuraSettingRow(
                    systemImage: "info.circle.fill",
                    tint: .auraSky,
                    title: isEnglish ? "About AuraTune" : "AuraTune hakkında",
                    subtitle: isEnglish ? "Version, features and credits" : "Sürüm, özellikler ve bilgiler"
                ) {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.auraInkFaint)
                        .accessibilityHidden(true)
                }
                .padding(Self.rowInset)
                .auraCard(padding: Self.rowCardPadding)
                .contentShape(RoundedRectangle(cornerRadius: AuraLayout.cardRadius, style: .continuous))
            }
            .buttonStyle(AuraPressStyle(scale: 0.985))
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                title: isEnglish ? "Account" : "Hesap",
                subtitle: accountEmail
            )

            // Above the buttons: below them it would open behind the tab bar.
            if let accountError {
                AuraBanner(kind: .error, message: message(for: accountError))
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                Button(action: signOut) {
                    SettingsActionRow(
                        systemImage: "rectangle.portrait.and.arrow.right",
                        title: isEnglish ? "Log out" : "Çıkış yap"
                    )
                    .padding(Self.rowInset)
                    .contentShape(Rectangle())
                }
                .buttonStyle(AuraPressStyle(scale: 0.985))

                rowDivider

                Button {
                    deletePassword = ""
                    showDeleteConfirmation = true
                } label: {
                    SettingsActionRow(
                        systemImage: "trash",
                        title: isEnglish ? "Delete account" : "Hesabı sil",
                        tint: .auraNegative,
                        titleColor: .auraNegative,
                        isBusy: isDeletingAccount
                    )
                    .padding(Self.rowInset)
                    .contentShape(Rectangle())
                }
                .buttonStyle(AuraPressStyle(scale: 0.985))
                .disabled(isDeletingAccount)
            }
            .auraCard(padding: Self.rowCardPadding)
        }
    }

    // MARK: - Save dock

    private var saveDock: some View {
        AuraBottomBar {
            VStack(spacing: 10) {
                // Next to the button that was pressed, wherever the page is scrolled.
                if hasSaveFailed {
                    AuraBanner(kind: .error, message: saveFailedMessage)
                        // Any larger, and it would cover the page on a small phone.
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .transition(.opacity)
                }

                Button(action: saveChanges) {
                    HStack(spacing: 8) {
                        if viewModel.isSaving {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color.auraInkSoft)
                        } else {
                            Image(systemName: "checkmark")
                        }
                        Text(viewModel.isSaving
                            ? (isEnglish ? "Saving…" : "Kaydediliyor…")
                            : (isEnglish ? "Save changes" : "Değişiklikleri kaydet"))
                    }
                }
                .buttonStyle(AuraPrimaryButtonStyle())
                .disabled(!canSave)
                .accessibilityHint(trimmedName.isEmpty ? nameRequiredMessage : "")
            }
        }
    }

    // MARK: - Actions

    private func saveChanges() {
        isNameFocused = false
        hasSaveFailed = false
        Task {
            do {
                try await viewModel.saveSettings()
                AuraHaptics.success()
                UIAccessibility.post(notification: .announcement, argument: savedMessage)
                withAnimation { showSavedToast = true }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                withAnimation { showSavedToast = false }
            } catch {
                hasSaveFailed = true
                announceError(saveFailedMessage)
            }
        }
    }

    private func toggleGenre(_ genre: String) {
        AuraHaptics.select()
        withAnimation(Self.selectionAnimation) {
            viewModel.toggleGenre(genre)
            viewModel.checkChanges()
        }
    }

    private func selectPlatform(_ value: String) {
        guard viewModel.selectedPlatform != value else { return }
        AuraHaptics.select()
        withAnimation(Self.selectionAnimation) {
            viewModel.selectedPlatform = value
        }
    }

    private func repairDailyMusicNotification() {
        notificationTestMessage = nil
        notificationManager.requestAuthorization { granted in
            if granted {
                notificationManager.ensureDailyMusicNotification(for: draftProfile)
                return
            }

            notificationTestMessage = isEnglish
                ? "Enable notifications in Settings, then try again."
                : "Bildirimleri Ayarlar'dan açıp tekrar dene."
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
    }

    private func sendTestNotification() {
        notificationTestMessage = nil
        notificationManager.scheduleDailyMusicTest(for: draftProfile) { success in
            withAnimation {
                notificationTestMessage = success
                    ? (isEnglish ? "Test notification will arrive in 5 seconds." : "Test bildirimi 5 saniye içinde gelecek.")
                    : (isEnglish ? "Test could not be scheduled." : "Test bildirimi planlanamadı.")
            }
        }
    }

    private func refresh() {
        // Coming back from another tab, unsaved changes are still there.
        if let profile = firebaseManager.userProfile, !viewModel.hasChanges {
            viewModel.loadProfile(profile)
        }
        notificationManager.refreshDailyMusicScheduleStatus()
    }

    private func signOut() {
        do {
            try firebaseManager.signOut()
        } catch {
            showAccountError(.localized(AuthViewModel.messageKey(for: error)))
        }
    }

    private var deleteMessage: String {
        let warning = isEnglish
            ? "Your profile, reminders, friends and account will be permanently deleted."
            : "Profilin, hatırlatıcıların, arkadaşların ve hesabın kalıcı olarak silinecek."
        let step: String
        switch firebaseManager.socialProvider {
        case .apple:
            step = isEnglish ? "You will confirm with Apple." : "Apple ile onaylaman istenecek."
        case .google:
            step = isEnglish ? "You will confirm with Google." : "Google ile onaylaman istenecek."
        case nil:
            step = isEnglish ? "Enter your password to confirm." : "Onaylamak için şifreni yaz."
        }
        return warning + " " + step
    }

    private func deleteAccount() {
        let password = deletePassword
        deletePassword = ""
        accountError = nil

        guard !password.isEmpty || firebaseManager.socialProvider != nil else {
            showAccountError(.missingPassword)
            return
        }

        Task {
            isDeletingAccount = true
            defer { isDeletingAccount = false }
            do {
                try await firebaseManager.deleteCurrentAccount(password: password)
            } catch SocialSignInError.cancelled {
                // Closing Apple's or Google's sheet keeps the account.
            } catch {
                // The e-mail is known here, so only the password can be wrong.
                let key = AuthViewModel.messageKey(for: error)
                showAccountError(.localized(
                    key == "auth.error.invalidCredential" ? "auth.error.wrongPassword" : key
                ))
            }
        }
    }

    // MARK: - Errors

    /// Kept as a reason and worded when shown, so it follows the app language.
    private enum AccountError: Equatable {
        case missingPassword
        case localized(String)
    }

    private struct ErrorsShown: Equatable {
        let account: AccountError?
        let hasSaveFailed: Bool
    }

    private var errorsShown: ErrorsShown {
        ErrorsShown(account: accountError, hasSaveFailed: hasSaveFailed)
    }

    private var saveFailedMessage: String {
        isEnglish
            ? "Changes could not be saved. Check your connection and try again."
            : "Değişiklikler kaydedilemedi. Bağlantını kontrol edip tekrar dene."
    }

    private func message(for error: AccountError) -> String {
        switch error {
        case .missingPassword:
            return isEnglish
                ? "Enter your password to delete your account."
                : "Hesabını silmek için şifreni yazman gerekiyor."
        case .localized(let key):
            return languageManager.localized(key)
        }
    }

    private func showAccountError(_ error: AccountError) {
        accountError = error
        announceError(message(for: error))
    }

    private func announceError(_ message: String) {
        AuraHaptics.warning()
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

// MARK: - Rows

/// An account action as a row: `AuraSettingRow`'s layout with a title that
/// can carry the destructive tint and a spinner while the action runs.
private struct SettingsActionRow: View {
    let systemImage: String
    let title: String
    var tint: Color = .auraInkSoft
    var titleColor: Color = .auraInk
    var isBusy: Bool = false

    var body: some View {
        HStack(spacing: 14) {
            AuraIconTile(systemName: systemImage, tint: tint, size: 38)

            Text(title)
                .font(.body.weight(.medium))
                .foregroundStyle(titleColor)

            Spacer(minLength: 8)

            if isBusy {
                ProgressView()
                    .tint(tint)
            }
        }
        .frame(minHeight: AuraLayout.minTap)
    }
}
