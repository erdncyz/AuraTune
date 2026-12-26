import SwiftUI

// MARK: - Reminders tab

struct RemindersView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject private var remindersManager: RemindersManager
    @EnvironmentObject private var router: AppRouter
    @State private var selectedTab: ReminderTab = .water
    /// Kept here, so unsaved edits survive a look at the medicines or another tab.
    @State private var waterDraft = RemindersManager.shared.waterSettings

    enum ReminderTab { case water, medicine }

    private var isEnglish: Bool { languageManager.currentLanguage == "en" }
    private var isWater: Bool { selectedTab == .water }

    private var subtitle: String {
        if isWater {
            return isEnglish ? "Hydration, on your schedule" : "Su hedefin, senin programın"
        }
        return isEnglish ? "Your medicine schedule at a glance" : "İlaç programın tek bakışta"
    }

    private var segments: [AuraSegment<ReminderTab>] {
        [
            AuraSegment(
                value: ReminderTab.water,
                title: isEnglish ? "Water" : "Su",
                systemImage: "drop.fill"
            ),
            AuraSegment(
                value: ReminderTab.medicine,
                title: isEnglish ? "Medicine" : "İlaç",
                systemImage: "pills.fill"
            )
        ]
    }

    var body: some View {
        AuraScreen(
            eyebrow: isEnglish ? "Daily care" : "Günlük bakım",
            title: isEnglish ? "Reminders" : "Hatırlatıcılar",
            subtitle: subtitle,
            palette: isWater ? AuraPalette.ocean : AuraPalette.violet,
            spacing: 24
        ) {
            AuraSegmentedControl(
                selection: $selectedTab,
                segments: segments,
                tint: isWater ? Color.auraWater : Color.auraMedicine
            )

            if isWater {
                WaterReminderSection(isEnglish: isEnglish, draftSettings: $waterDraft)
                    .transition(sectionTransition(drift: -16))
            } else {
                MedicineReminderSection(isEnglish: isEnglish)
                    .transition(sectionTransition(drift: 16))
            }
        }
        .onChange(of: router.waterRequests) { _, _ in selectedTab = .water }
        // A plan that arrives from the account replaces the draft, unless it was edited.
        .onChange(of: WaterPlan(remindersManager.waterSettings)) { old, _ in
            if WaterPlan(waterDraft) == old {
                waterDraft = remindersManager.waterSettings
            }
        }
    }

    /// A cross-fade with a slight drift from the side of the chosen segment.
    private func sectionTransition(drift: CGFloat) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: drift)),
            removal: .opacity
        )
    }
}

// MARK: - Water

struct WaterReminderSection: View {
    let isEnglish: Bool
    @Binding var draftSettings: WaterSettings
    @EnvironmentObject var remindersManager: RemindersManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    @State private var showSaved: Bool = false
    @State private var isLoadingMotivations: Bool = false
    @State private var showUndoBanner: Bool = false
    @State private var lastLog: (before: ReminderSnapshot, after: ReminderSnapshot)?
    @State private var undoDismissTask: Task<Void, Never>?

    @State private var showsContainerSheet = false

    private let intervalOptions = [15, 30, 45, 60, 90, 120, 180, 240]
    private let goalRange: ClosedRange<Double> = 1.0...4.5

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            todayHero
            planSection
            widgetSection
        }
    }

    // MARK: - Derived state

    /// What was drunk comes from the manager and the goal from the draft, so
    /// the hero previews a new goal while the slider moves.
    private var progressFraction: Double {
        guard draftSettings.dailyGoalLiters > 0 else { return 0 }
        return min(remindersManager.waterSettings.litersToday / draftSettings.dailyGoalLiters, 1.0)
    }

    private var isGoalReached: Bool {
        remindersManager.waterSettings.litersToday >= draftSettings.dailyGoalLiters
    }

    private var hasUnsavedChanges: Bool {
        WaterPlan(draftSettings) != WaterPlan(remindersManager.waterSettings)
    }

    private var needsInitialSave: Bool {
        !remindersManager.hasSavedWaterSettings
    }

    /// Reminders are laid out from the start time up to the end time, so a
    /// range that runs backwards leaves nothing to schedule.
    private var endsBeforeStart: Bool {
        let plan = WaterPlan(draftSettings)
        return plan.endMinute < plan.startMinute
    }

    /// From this text size on, a button or figure beside a sentence leaves no
    /// room for its words, so it goes below them.
    private var needsStackedRows: Bool { dynamicTypeSize >= .xxxLarge }

    // MARK: - Formatting

    /// Quarter-litre amounts in the app's language: 2, 2.5, 2.25 (2,25 in Turkish).
    private func litres(_ value: Double, minimumFractionDigits: Int = 0) -> String {
        value.formatted(
            .number
                .precision(.fractionLength(minimumFractionDigits...2))
                .locale(Locale(identifier: isEnglish ? "en" : "tr"))
        )
    }

    private var percentText: String {
        let percent = Int((progressFraction * 100).rounded())
        return isEnglish ? "\(percent)%" : "%\(percent)"
    }

    private func intervalLabel(_ minutes: Int) -> String {
        switch minutes {
        case 60: return isEnglish ? "Every 1 hr" : "Her 1 saat"
        case 90: return isEnglish ? "Every 1.5 hr" : "Her 1,5 saat"
        case 120: return isEnglish ? "Every 2 hr" : "Her 2 saat"
        case 180: return isEnglish ? "Every 3 hr" : "Her 3 saat"
        case 240: return isEnglish ? "Every 4 hr" : "Her 4 saat"
        default:
            return isEnglish ? "Every \(minutes) min" : "Her \(minutes) dk"
        }
    }

    private func shortIntervalLabel(_ minutes: Int) -> String {
        guard minutes >= 60 else {
            return isEnglish ? "\(minutes) min" : "\(minutes) dk"
        }
        let hours = (Double(minutes) / 60).formatted(
            .number.locale(Locale(identifier: isEnglish ? "en_US" : "tr_TR"))
        )
        return isEnglish ? "\(hours) hr" : "\(hours) saat"
    }

    // MARK: - Today

    private var todayHero: some View {
        VStack(spacing: 0) {
            AuraOnAuraBadge(
                text: isEnglish ? "Today's progress" : "Bugünkü ilerleme",
                systemImage: "drop.fill"
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            todayFigures
                .padding(.top, 20)

            containerRow
                .padding(.top, 20)

            logButtons
                .padding(.top, 20)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                AuraBackdrop(palette: .ocean, animated: true)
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
        .sheet(isPresented: $showsContainerSheet) {
            WaterContainerSheet(
                isEnglish: isEnglish,
                goalMillilitres: goalMillilitres,
                current: container
            ) { chosen in
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    remindersManager.chooseContainer(chosen)
                }
            }
        }
    }

    /// The bottle fills up with the day, next to what has been drunk so far.
    private var todayFigures: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 18))
            : AnyLayout(HStackLayout(spacing: 22))

        return layout {
            LiveWaterContainer(style: container.style, level: progressFraction)
                .frame(maxWidth: 150)
                .frame(height: 196)
                .id(container.style)
                .transition(.scale(scale: 0.85).combined(with: .opacity))

            VStack(alignment: .leading, spacing: 4) {
                Text(percentText)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white.opacity(0.80))
                    .contentTransition(.numericText())

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(litres(remindersManager.waterSettings.litersToday))
                        .font(.system(size: 54, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(verbatim: "L")
                        .font(.title2.weight(.semibold))
                }
                .foregroundStyle(.white)

                Text(goalText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))

                Group {
                    if isGoalReached {
                        Label(isEnglish ? "Goal reached" : "Hedefe ulaştın", systemImage: "sparkles")
                    } else {
                        Text(remainingText)
                            .contentTransition(.numericText())
                    }
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.top, 10)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEnglish ? "Water today" : "Bugün içilen su")
        .accessibilityValue(progressDescription)
    }

    private var container: WaterContainer { remindersManager.waterSettings.container }

    /// The goal of the draft, as everywhere in the hero.
    private var goalMillilitres: Int { draftSettings.dailyGoalMillilitres }

    private var goalText: String {
        let goal = litres(draftSettings.dailyGoalLiters)
        return isEnglish ? "Goal \(goal) L" : "Hedef \(goal) L"
    }

    private var progressDescription: String {
        let drunk = litres(remindersManager.waterSettings.litersToday)
        let goal = litres(draftSettings.dailyGoalLiters)
        let percent = Int((progressFraction * 100).rounded())
        return isEnglish
            ? "\(drunk) of \(goal) litres, \(percent) percent"
            : "\(drunk) litre içildi, hedef \(goal) litre, yüzde \(percent)"
    }

    /// "2 bottles to go"
    private var remainingText: String {
        let remaining = max(goalMillilitres - remindersManager.waterSettings.millilitresToday, 0)
        let count = container.counted(container.count(for: remaining), isEnglish: isEnglish)
        return isEnglish ? "\(count) to go" : "\(count) kaldı"
    }

    /// The chosen bottle; a tap changes it.
    private var containerRow: some View {
        Button {
            AuraHaptics.tap()
            showsContainerSheet = true
        } label: {
            HStack(spacing: 12) {
                WaterContainerArt(style: container.style, level: 1)
                    .frame(width: 32, height: 40)

                VStack(alignment: .leading, spacing: 1) {
                    Text(remindersManager.waterSettings.chosenContainer == nil
                         ? (isEnglish ? "Choose your bottle" : "Şişeni seç")
                         : container.style.name(isEnglish: isEnglish))
                        .font(.subheadline.weight(.bold))
                    Text(container.amountText(isEnglish: isEnglish))
                        .font(.footnote.weight(.medium))
                        .opacity(0.84)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(AuraPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isEnglish ? "Changes your bottle" : "Şişeni değiştirir")
    }

    private var logButtons: some View {
        VStack(spacing: 10) {
            Button {
                log { remindersManager.logContainer() }
            } label: {
                Label(container.logTitle(isEnglish: isEnglish), systemImage: "plus.circle.fill")
            }
            .buttonStyle(AuraOnAuraButtonStyle())
            // The saved goal: the draft does not count until it is saved.
            .disabled(!remindersManager.waterSettings.canLog(container.millilitres))

            // Undo takes the place of the second button, where the tab bar does not cover it.
            if showUndoBanner {
                undoRow
                    .transition(.opacity)
            } else if container.style != .glass {
                // For the glass in between, without changing the bottle.
                Button {
                    log { remindersManager.logGlass() }
                } label: {
                    Label(isEnglish ? "Just a glass · 250 ml" : "Sadece bir bardak · 250 ml", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .auraButtonLabel(horizontal: 16, minHeight: AuraLayout.minTap)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(AuraPressStyle())
                .disabled(!remindersManager.waterSettings.canLog(WaterContainer.glassMillilitres))
                .transition(.opacity)
            }
        }
    }

    private var undoRow: some View {
        let layout = needsStackedRows
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))

        return layout {
            Text(isEnglish
                 ? "Logged. Tap undo if this was accidental."
                 : "Kaydedildi. Yanlışlıkla bastıysan geri al.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: undoLastLog) {
                Label(isEnglish ? "Undo" : "Geri al", systemImage: "arrow.uturn.backward")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Color.white.opacity(0.22), in: Capsule())
                    .frame(minHeight: AuraLayout.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AuraPressStyle(scale: 0.94))
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
    }

    private func log(_ action: () -> Void) {
        AuraHaptics.success()

        // First, so that undo cannot bring yesterday's water back.
        remindersManager.resetWaterIfNewDay()
        let before = remindersManager.current

        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            action()
            showUndoBanner = true
        }
        lastLog = (before, remindersManager.current)

        undoDismissTask?.cancel()
        undoDismissTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation {
                    showUndoBanner = false
                }
                lastLog = nil
            }
        }
    }

    private func undoLastLog() {
        guard let lastLog else { return }
        AuraHaptics.tap()

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            remindersManager.undoWater(before: lastLog.before, after: lastLog.after)
            showUndoBanner = false
        }
        undoDismissTask?.cancel()
        self.lastLog = nil
    }

    // MARK: - Plan

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                // The same word in both languages.
                eyebrow: "Plan",
                title: isEnglish ? "When should we remind you?" : "Ne zaman hatırlatalım?"
            )

            planCard
        }
        .padding(.top, 8)
    }

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            reminderToggle

            if draftSettings.isEnabled {
                planDetails
                    .transition(.opacity)
            }

            saveButton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    private var reminderToggle: some View {
        AuraSettingRow(
            systemImage: "bell.badge.fill",
            tint: .auraWater,
            title: isEnglish ? "Water reminders" : "Su hatırlatıcısı",
            subtitle: isEnglish
                ? "Regular nudges during your active hours"
                : "Aktif saatlerinde düzenli bildirimler",
            stacksControl: true
        ) {
            Toggle(
                isEnglish ? "Water reminders" : "Su hatırlatıcısı",
                isOn: $draftSettings.isEnabled.animation(.spring(response: 0.36, dampingFraction: 0.86))
            )
            .labelsHidden()
            .tint(.auraWater)
        }
    }

    private var planDetails: some View {
        VStack(alignment: .leading, spacing: 18) {
            AuraDivider()
            intervalPicker
            AuraDivider()
            activeHours
            AuraDivider()
            goalPicker
            motivationStatus
        }
    }

    private var intervalPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuraFieldLabel(text: isEnglish ? "Reminder interval" : "Hatırlatma aralığı")

            if dynamicTypeSize.isAccessibilitySize {
                AuraFlowLayout(spacing: 8) {
                    ForEach(intervalOptions, id: \.self) { minutes in
                        AuraChip(
                            title: intervalLabel(minutes),
                            isSelected: draftSettings.intervalMinutes == minutes,
                            tint: .auraWater
                        ) {
                            selectInterval(minutes)
                        }
                    }
                }
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                    spacing: 8
                ) {
                    ForEach(intervalOptions, id: \.self, content: intervalTile)
                }
            }
        }
    }

    /// Two even rows of four. The field's own label already says "interval",
    /// so a tile only carries the time; VoiceOver still hears the full phrase.
    private func intervalTile(_ minutes: Int) -> some View {
        let isSelected = draftSettings.intervalMinutes == minutes

        return Button {
            selectInterval(minutes)
        } label: {
            Text(shortIntervalLabel(minutes))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isSelected ? Color.auraWater.auraReadableLabel(in: colorScheme) : Color.auraInk)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: AuraLayout.minTap)
                .background(isSelected ? Color.auraWater : Color.auraFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(AuraPressStyle(scale: 0.94))
        .accessibilityLabel(intervalLabel(minutes))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var activeHours: some View {
        VStack(alignment: .leading, spacing: 10) {
            AuraFieldLabel(text: isEnglish ? "Active hours" : "Aktif saatler")

            timeRow(
                title: isEnglish ? "Start" : "Başlangıç",
                systemImage: "sunrise.fill",
                selection: $draftSettings.startTime
            )
            timeRow(
                title: isEnglish ? "End" : "Bitiş",
                systemImage: "moon.stars.fill",
                selection: $draftSettings.endTime
            )

            if endsBeforeStart {
                AuraBanner(
                    kind: .warning,
                    message: isEnglish
                        ? "The end time is before the start time, so no reminders will be scheduled."
                        : "Bitiş saati başlangıç saatinden önce olduğu için hatırlatma planlanmaz."
                )
                .transition(.opacity)
            }
        }
    }

    private func timeRow(title: String, systemImage: String, selection: Binding<Date>) -> some View {
        AuraSettingRow(systemImage: systemImage, tint: .auraWater, title: title, stacksControl: true) {
            DatePicker(
                title,
                selection: selection.animation(.easeOut(duration: 0.22)),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(.auraWater)
        }
    }

    private var goalPicker: some View {
        let headerLayout = needsStackedRows
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        return VStack(alignment: .leading, spacing: 10) {
            headerLayout {
                AuraFieldLabel(text: isEnglish ? "Daily goal" : "Günlük hedef")

                if !needsStackedRows { Spacer(minLength: 0) }

                Text(goalSummary)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.auraInk)
                    .lineLimit(needsStackedRows ? nil : 1)
                    .minimumScaleFactor(0.8)
            }

            Slider(value: $draftSettings.dailyGoalLiters, in: goalRange, step: 0.25)
                .tint(.auraWater)
                .accessibilityLabel(isEnglish ? "Daily goal" : "Günlük hedef")
                .accessibilityValue(goalSummary)

            HStack {
                Text(verbatim: "\(litres(goalRange.lowerBound)) L")
                Spacer(minLength: 0)
                Text(verbatim: "\(litres(goalRange.upperBound)) L")
            }
            .font(.caption)
            .foregroundStyle(Color.auraInkFaint)
            .accessibilityHidden(true)
        }
    }

    /// In litres and in what the listener drinks from.
    private var goalSummary: String {
        let amount = litres(draftSettings.dailyGoalLiters, minimumFractionDigits: 1)
        let count = container.counted(container.count(for: goalMillilitres), isEnglish: isEnglish)
        return isEnglish ? "\(amount) litres · \(count)" : "\(amount) litre · \(count)"
    }

    private var motivationStatus: some View {
        HStack(spacing: 10) {
            if isLoadingMotivations {
                ProgressView()
                    .controlSize(.small)
                    .tint(.auraWater)
                Text(isEnglish ? "AI is writing your messages…" : "AI sana özel mesajlar yazıyor…")
                    .foregroundStyle(Color.auraInkSoft)
            } else if !remindersManager.waterMotivations.isEmpty {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.auraWater)
                    .accessibilityHidden(true)
                Text(isEnglish
                     ? "\(remindersManager.waterMotivations.count) AI messages ready"
                     : "\(remindersManager.waterMotivations.count) AI mesajı hazır")
                    .foregroundStyle(Color.auraInk)
                Spacer(minLength: 0)
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.auraPositive)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.auraInkFaint)
                    .accessibilityHidden(true)
                Text(isEnglish ? "AI writes you personal messages when you save" : "Kaydettiğinde AI sana özel mesajlar yazar")
                    .foregroundStyle(Color.auraInkSoft)
            }
        }
        .font(.footnote.weight(.medium))
        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
        .auraTile(padding: 12)
        .accessibilityElement(children: .combine)
    }

    private var saveButtonTitle: String {
        if isLoadingMotivations {
            return isEnglish ? "Saving…" : "Kaydediliyor…"
        }
        if showSaved {
            return isEnglish ? "Saved!" : "Kaydedildi!"
        }
        if needsInitialSave || hasUnsavedChanges {
            return isEnglish ? "Save settings" : "Kaydet"
        }
        return isEnglish ? "Up to date" : "Güncel"
    }

    private var saveButtonIcon: String {
        if isLoadingMotivations {
            return "hourglass"
        }
        if showSaved || (!hasUnsavedChanges && !needsInitialSave) {
            return "checkmark.circle.fill"
        }
        return "square.and.arrow.down.fill"
    }

    private var saveButton: some View {
        Button(action: saveSettings) {
            HStack(spacing: 8) {
                Image(systemName: saveButtonIcon)
                Text(saveButtonTitle)
            }
        }
        .buttonStyle(AuraPrimaryButtonStyle(tint: showSaved ? Color.auraPositive : Color.auraWater))
        .disabled(((!hasUnsavedChanges && !needsInitialSave) && !showSaved) || isLoadingMotivations)
    }

    private func selectInterval(_ minutes: Int) {
        guard draftSettings.intervalMinutes != minutes else { return }
        AuraHaptics.select()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            draftSettings.intervalMinutes = minutes
        }
    }

    private func saveSettings() {
        AuraHaptics.success()

        withAnimation {
            remindersManager.saveWaterSettings(draftSettings)
            showSaved = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation { showSaved = false }
        }
        if draftSettings.isEnabled {
            isLoadingMotivations = true
            Task {
                let manager = remindersManager
                await manager.fetchAndRescheduleMotivations()
                isLoadingMotivations = false
            }
        }
    }

    // MARK: - Widget

    private var widgetSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                // In capitals: Turkish upper-casing would dot the I.
                eyebrow: "WIDGET",
                title: isEnglish ? "Water on your Home Screen" : "Su takibin ana ekranında"
            )

            WidgetPromoCard(kind: .water, isEnglish: isEnglish)
        }
        .padding(.top, 8)
    }
}

// MARK: - Plan

/// What the plan card edits, without the day's count.
private struct WaterPlan: Equatable {
    let isEnabled: Bool
    let intervalMinutes: Int
    let dailyGoalCentilitres: Int
    let startMinute: Int
    let endMinute: Int

    init(_ settings: WaterSettings) {
        isEnabled = settings.isEnabled
        intervalMinutes = settings.intervalMinutes
        dailyGoalCentilitres = Int((settings.dailyGoalLiters * 100).rounded())
        startMinute = Self.minuteOfDay(settings.startTime)
        endMinute = Self.minuteOfDay(settings.endTime)
    }

    private static func minuteOfDay(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
