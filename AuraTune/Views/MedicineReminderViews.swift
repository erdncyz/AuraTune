import SwiftUI

// MARK: - Medicine section

/// The Medicine half of the Reminders tab: every medicine with its daily
/// times, the way to add another, and today's "took it / skipped" log.
///
/// It is a direct child of the tab's `AuraScreen`, so it only brings
/// full-width blocks: no page padding and no scroll view of its own.
struct MedicineReminderSection: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let isEnglish: Bool

    @EnvironmentObject private var remindersManager: RemindersManager
    @State private var showAddSheet = false
    @State private var editingMedicine: MedicineReminder?
    @State private var medicineToDelete: MedicineReminder?

    private var medicines: [MedicineReminder] { remindersManager.medicines }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            scheduleBlock
            logCard
        }
        .sheet(isPresented: $showAddSheet) {
            MedicineEditSheet(isEnglish: isEnglish, medicine: nil) { (medicine: MedicineReminder) in
                remindersManager.addMedicine(medicine)
            }
        }
        .sheet(item: $editingMedicine) { (medicine: MedicineReminder) in
            MedicineEditSheet(isEnglish: isEnglish, medicine: medicine) { (updated: MedicineReminder) in
                remindersManager.updateMedicine(updated)
            }
        }
        .alert(
            isEnglish ? "Delete medicine?" : "İlaç silinsin mi?",
            isPresented: Binding(
                get: { medicineToDelete != nil },
                set: { isPresented in if !isPresented { medicineToDelete = nil } }
            ),
            presenting: medicineToDelete
        ) { (medicine: MedicineReminder) in
            Button(isEnglish ? "Cancel" : "Vazgeç", role: .cancel) {}
            Button(isEnglish ? "Delete" : "Sil", role: .destructive) {
                deleteMedicine(medicine)
            }
        } message: { (medicine: MedicineReminder) in
            Text(isEnglish
                ? "“\(medicine.name)” and its reminders will be removed."
                : "“\(medicine.name)” ve hatırlatmaları kaldırılacak.")
        }
    }

    // MARK: - Schedule

    private var scheduleBlock: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuraSectionHeader(
                eyebrow: scheduleEyebrow,
                title: isEnglish ? "Your medicines" : "İlaçların"
            )
            .contentTransition(.numericText())
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: scheduleEyebrow)

            if medicines.isEmpty {
                emptyState
                    .transition(.opacity)
            } else {
                VStack(spacing: 12) {
                    ForEach(medicines) { (medicine: MedicineReminder) in
                        medicineCard(medicine)
                            .transition(.opacity)
                    }
                }
                .transition(.opacity)

                addButton
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.85), value: medicines.map(\.id))
    }

    /// Reminders that ring each day: one for every time of every medicine that is on.
    private var dailyReminderCount: Int {
        medicines.reduce(0) { (total: Int, medicine: MedicineReminder) -> Int in
            medicine.isEnabled ? total + medicine.times.count : total
        }
    }

    private var scheduleEyebrow: String {
        guard !medicines.isEmpty else { return isEnglish ? "Schedule" : "Program" }

        let count = dailyReminderCount
        guard count > 0 else { return isEnglish ? "Reminders off" : "Hatırlatmalar kapalı" }

        if isEnglish {
            return count == 1 ? "1 reminder a day" : "\(count) reminders a day"
        }
        return "Günde \(count) hatırlatma"
    }

    private var emptyState: some View {
        AuraEmptyStateView(
            systemImage: "pills.fill",
            title: isEnglish ? "No medicine reminders yet" : "Henüz ilaç hatırlatıcısı yok",
            message: isEnglish
                ? "Add a medicine and the times you take it. AuraTune will remind you every day."
                : "İlacını ve saatlerini ekle; AuraTune her gün vaktinde hatırlatsın.",
            palette: .violet,
            actionTitle: isEnglish ? "Add medicine" : "İlaç ekle",
            action: presentAddSheet
        )
        .auraCard(padding: 0)
    }

    private var addButton: some View {
        Button(action: presentAddSheet) {
            Label(isEnglish ? "Add medicine" : "İlaç ekle", systemImage: "plus")
        }
        .buttonStyle(AuraSecondaryButtonStyle(tint: .auraMedicine))
    }

    // MARK: - Medicine card

    private func medicineCard(_ medicine: MedicineReminder) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                // Goes quiet with the reminder, so a paused medicine reads as paused.
                AuraIconTile(
                    systemName: "pills.fill",
                    tint: medicine.isEnabled ? Color.auraMedicine : Color.auraInkFaint,
                    size: 44
                )

                medicineTitle(medicine)

                Spacer(minLength: 8)

                enableToggle(for: medicine)
            }

            AuraDivider()

            HStack(spacing: 8) {
                timeBadges(for: medicine)
                optionsMenu(for: medicine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard(padding: 16)
        .animation(.easeOut(duration: 0.2), value: medicine.isEnabled)
    }

    private func medicineTitle(_ medicine: MedicineReminder) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(medicine.name)
                .font(.headline)
                .foregroundStyle(medicine.isEnabled ? Color.auraInk : Color.auraInkSoft)
                .fixedSize(horizontal: false, vertical: true)

            Text(medicine.dose)
                .font(.subheadline)
                .foregroundStyle(Color.auraInkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        // As tall as the icon tile, so a single line still sits on its centre.
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func enableToggle(for medicine: MedicineReminder) -> some View {
        let label: String = isEnglish ? "\(medicine.name) reminder" : "\(medicine.name) hatırlatıcısı"
        let isOn = Binding<Bool>(
            get: { medicine.isEnabled },
            set: { _ in remindersManager.toggleMedicine(medicine) }
        )

        return Toggle(label, isOn: isOn)
            .labelsHidden()
            .tint(.auraMedicine)
            .frame(minHeight: AuraLayout.minTap)
    }

    private func timeBadges(for medicine: MedicineReminder) -> some View {
        let times: [String] = medicine.times.map { (time: Date) -> String in timeString(time) }
        let summary: String = (isEnglish ? "Reminder times: " : "Hatırlatma saatleri: ")
            + times.joined(separator: ", ")

        return AuraFlowLayout(spacing: 8) {
            ForEach(Array(times.enumerated()), id: \.offset) { _, time in
                AuraBadge(
                    text: time,
                    systemImage: "clock.fill",
                    tint: medicine.isEnabled ? Color.auraMedicine : Color.auraInkSoft
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityHidden(times.isEmpty)
    }

    private func optionsMenu(for medicine: MedicineReminder) -> some View {
        Menu {
            Button {
                editingMedicine = medicine
            } label: {
                Label(isEnglish ? "Edit" : "Düzenle", systemImage: "pencil")
            }

            Button(role: .destructive) {
                medicineToDelete = medicine
            } label: {
                Label(isEnglish ? "Delete" : "Sil", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: AuraLayout.minTap * 0.38, weight: .semibold))
                .foregroundStyle(Color.auraInkSoft)
                .frame(width: AuraLayout.minTap, height: AuraLayout.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(isEnglish ? "Medicine options" : "İlaç seçenekleri")
        // Pulls the glyph toward the card's edge and keeps the row as low as its
        // badges; the 44 pt target reaches into the card's padding.
        .padding(.trailing, -8)
        .padding(.vertical, -6)
    }

    // MARK: - Today's log

    private var logCard: some View {
        let log = remindersManager.medicineRewards
        // One tile per row at accessibility sizes: half a card is too narrow for the words.
        let pair = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AuraIconTile(systemName: "cross.case.fill", tint: .auraMedicine)

                Text(loc("medicine.rewards.title"))
                    .font(.auraTitle3)
                    .foregroundStyle(Color.auraInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }

            pair {
                AuraStatTile(
                    value: "\(log.todayTookActions)",
                    label: loc("medicine.rewards.action.took"),
                    systemImage: "checkmark.circle.fill",
                    tint: .auraPositive
                )

                AuraStatTile(
                    value: "\(log.todaySkippedActions)",
                    label: loc("medicine.rewards.action.skipped"),
                    systemImage: "xmark.circle.fill",
                    tint: .auraNegative
                )
            }
            // Both tiles are as tall as the taller one.
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
            .animation(
                .spring(response: 0.4, dampingFraction: 0.8),
                value: [log.todayTookActions, log.todaySkippedActions]
            )

            Text(loc("medicine.rewards.caption"))
                .font(.footnote)
                .foregroundStyle(Color.auraInkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    // MARK: - Actions

    private func presentAddSheet() {
        AuraHaptics.tap()
        showAddSheet = true
    }

    private func deleteMedicine(_ medicine: MedicineReminder) {
        guard let index = remindersManager.medicines.firstIndex(where: { $0.id == medicine.id }) else { return }
        remindersManager.deleteMedicine(at: IndexSet(integer: index))
    }

    // MARK: - Helpers

    private func loc(_ key: String) -> String {
        LanguageManager.shared.localized(key)
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isEnglish ? "en" : "tr")
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}

// MARK: - Edit sheet

/// Adds a medicine or edits an existing one: its name, its dose and the times
/// of day to be reminded at.
struct MedicineEditSheet: View {
    let isEnglish: Bool
    let medicine: MedicineReminder?
    let onSave: (MedicineReminder) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var name: String
    @State private var dose: String
    @State private var slots: [MedicineEditSlot]
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case dose
    }

    private static let timesCardID = "medicineEdit.times"

    /// Seeds the form here rather than on appear, so editing never opens on
    /// empty fields for a frame.
    init(isEnglish: Bool, medicine: MedicineReminder?, onSave: @escaping (MedicineReminder) -> Void) {
        self.isEnglish = isEnglish
        self.medicine = medicine
        self.onSave = onSave

        let savedTimes: [Date] = medicine?.times ?? []
        let times: [Date] = savedTimes.isEmpty ? [MedicineReminder.defaultTime()] : savedTimes

        _name = State(initialValue: medicine?.name ?? "")
        _dose = State(initialValue: medicine?.dose ?? "")
        _slots = State(initialValue: times.map { (time: Date) -> MedicineEditSlot in
            MedicineEditSlot(time: time)
        })
    }

    private var title: String {
        if medicine != nil {
            return isEnglish ? "Edit medicine" : "İlacı düzenle"
        }
        return isEnglish ? "Add medicine" : "İlaç ekle"
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// What an empty dose field is saved as.
    private var defaultDose: String {
        isEnglish ? "1 dose" : "1 doz"
    }

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            AuraSheet(
                title: title,
                subtitle: isEnglish
                    ? "Set its name, dose and reminder times."
                    : "Adını, dozunu ve hatırlatma saatlerini belirle.",
                closeLabel: isEnglish ? "Cancel" : "İptal",
                onClose: { dismiss() }
            ) {
                detailsCard
                timesCard
                    .id(Self.timesCardID)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                saveBar
            }
            .onChange(of: slots.count) { oldCount, newCount in
                // Keeps the new row and the add button in view as the card grows.
                guard newCount > oldCount else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    proxy.scrollTo(Self.timesCardID, anchor: .bottom)
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }

    // MARK: - Details

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            inputField(
                isEnglish ? "Medicine name" : "İlaç adı",
                prompt: isEnglish ? "e.g. Vitamin D" : "örn. D vitamini",
                text: $name,
                field: .name
            )

            VStack(alignment: .leading, spacing: 8) {
                inputField(
                    isEnglish ? "Dose" : "Doz",
                    prompt: isEnglish ? "e.g. 1 tablet" : "örn. 1 tablet",
                    text: $dose,
                    field: .dose
                )

                Text(doseNote)
                    .font(.footnote)
                    .foregroundStyle(Color.auraInkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    private var doseNote: String {
        isEnglish
            ? "Leave it empty to save it as “\(defaultDose)”."
            : "Boş bırakırsan “\(defaultDose)” olarak kaydedilir."
    }

    private func inputField(
        _ label: String,
        prompt: String,
        text: Binding<String>,
        field: Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // The field carries the same words as its accessibility label.
            AuraFieldLabel(text: label)
                .accessibilityHidden(true)

            TextField(prompt, text: text, prompt: Text(prompt).foregroundStyle(Color.auraInkFaint))
                .accessibilityLabel(label)
                .focused($focusedField, equals: field)
                .submitLabel(field == .name ? .next : .done)
                .onSubmit {
                    focusedField = field == .name ? .dose : nil
                }
                .auraInput(isFocused: focusedField == field)
                .contentShape(Rectangle())
                .onTapGesture {
                    focusedField = field
                }
        }
    }

    // MARK: - Times

    private var timesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                AuraFieldLabel(text: isEnglish ? "Reminder times" : "Hatırlatma saatleri")
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 0) {
                    ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                        timeRow(slot, number: index + 1)
                            .transition(.opacity)

                        if index < slots.count - 1 {
                            AuraDivider(leading: showsRowTitles ? 50 : 0)
                        }
                    }
                }
            }

            Button(action: addTime) {
                Label(isEnglish ? "Add time" : "Saat ekle", systemImage: "plus")
            }
            .buttonStyle(AuraSecondaryButtonStyle(tint: .auraMedicine, height: 46))

            Text(scheduleNote)
                .font(.footnote)
                .foregroundStyle(Color.auraInkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard()
    }

    /// Saving leaves a paused medicine paused, so the note must not promise alerts for it.
    private var scheduleNote: String {
        if medicine?.isEnabled == false {
            return isEnglish
                ? "This reminder is off. Turn it on to be notified at these times every day."
                : "Bu hatırlatıcı kapalı. Açtığında her gün bu saatlerde bildirim alırsın."
        }
        return isEnglish
            ? "You'll be notified at these times every day."
            : "Her gün bu saatlerde bildirim alırsın."
    }

    /// At accessibility text sizes the picker needs the whole row.
    private var showsRowTitles: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    private func timeRow(_ slot: MedicineEditSlot, number: Int) -> some View {
        let label: String = isEnglish ? "Reminder \(number)" : "\(number). hatırlatma"

        return HStack(spacing: 12) {
            if showsRowTitles {
                AuraIconTile(systemName: "clock.fill", tint: .auraMedicine, size: 38)

                // The picker carries the same words as its accessibility label.
                Text(label)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.auraInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityHidden(true)

                Spacer(minLength: 4)

                timePicker(for: slot, label: label)
            } else {
                timePicker(for: slot, label: label)

                Spacer(minLength: 4)
            }

            // A medicine always keeps at least one time.
            if slots.count > 1 {
                removeButton(for: slot, number: number)
            }
        }
        .frame(minHeight: 56)
    }

    private func timePicker(for slot: MedicineEditSlot, label: String) -> some View {
        DatePicker(label, selection: timeBinding(for: slot), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(.auraMedicine)
    }

    private func removeButton(for slot: MedicineEditSlot, number: Int) -> some View {
        let label: String = isEnglish ? "Remove reminder \(number)" : "\(number). hatırlatmayı kaldır"

        return Button {
            removeTime(slot)
        } label: {
            Image(systemName: "minus")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.auraNegative)
                .frame(width: 30, height: 30)
                .background(Color.auraNegative.opacity(0.12), in: Circle())
                .frame(width: AuraLayout.minTap, height: AuraLayout.minTap, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(AuraPressStyle(scale: 0.9))
        .accessibilityLabel(label)
        // The 44 pt target reaches toward the picker, so the circle stays close to it.
        .padding(.leading, -8)
        .transition(.scale.combined(with: .opacity))
    }

    /// Looks the time up by id, so a row on its way out never reads past the end of the list.
    private func timeBinding(for slot: MedicineEditSlot) -> Binding<Date> {
        Binding<Date>(
            get: { slots.first(where: { $0.id == slot.id })?.time ?? slot.time },
            set: { (newTime: Date) in
                guard let index = slots.firstIndex(where: { $0.id == slot.id }) else { return }
                slots[index].time = newTime
            }
        )
    }

    // MARK: - Save

    private var saveBar: some View {
        AuraBottomBar {
            Button(action: save) {
                Text(isEnglish ? "Save" : "Kaydet")
            }
            .buttonStyle(AuraPrimaryButtonStyle(tint: .auraMedicine))
            .disabled(!canSave)
            .animation(.easeOut(duration: 0.2), value: canSave)
            .accessibilityHint(canSave ? "" : (isEnglish ? "Enter a medicine name first" : "Önce ilaç adını gir"))
        }
    }

    // MARK: - Actions

    private func addTime() {
        AuraHaptics.select()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            slots.append(MedicineEditSlot(time: MedicineReminder.defaultTime()))
        }
    }

    private func removeTime(_ slot: MedicineEditSlot) {
        guard slots.count > 1 else { return }
        AuraHaptics.tap()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            slots.removeAll { $0.id == slot.id }
        }
    }

    private func save() {
        guard canSave else { return }

        let times: [Date] = slots.map(\.time)
        var result = medicine ?? MedicineReminder(name: name, dose: dose, times: times)
        result.name = name
        result.dose = dose.isEmpty ? defaultDose : dose
        result.times = times

        AuraHaptics.success()
        onSave(result)
        dismiss()
    }
}

/// One reminder time while it is being edited. The id keeps a row's identity
/// stable as times are added and removed around it.
private struct MedicineEditSlot: Identifiable {
    let id = UUID()
    var time: Date
}
