import Foundation

/// Everything the reminders keep for one account.
nonisolated struct ReminderSnapshot: Codable, Equatable {
    var waterSettings = WaterSettings()
    var medicines: [MedicineReminder] = []
    var waterMotivations: [String] = []
    var medicineRewards = MedicineRewardState()
}

/// The account's cloud document. A part is nil when the document does not have
/// it, or when it has not changed and is left out of an upload.
nonisolated struct CloudReminderState: Codable {
    var waterSettings: WaterSettings?
    var medicines: [MedicineReminder]?
    var waterMotivations: [String]?
    var medicineRewards: MedicineRewardState?
    var updatedAt: Date?

    init() {}

    init(_ snapshot: ReminderSnapshot) {
        waterSettings = snapshot.waterSettings
        medicines = snapshot.medicines
        waterMotivations = snapshot.waterMotivations
        medicineRewards = snapshot.medicineRewards
    }

    init(document: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: document)
        self = try JSONDecoder().decode(CloudReminderState.self, from: data)
    }

    /// The fields that turn this document into `snapshot`; empty when it already is.
    func changes(to snapshot: ReminderSnapshot) throws -> [String: Any] {
        var changes = CloudReminderState()
        if waterSettings != snapshot.waterSettings { changes.waterSettings = snapshot.waterSettings }
        if medicines != snapshot.medicines { changes.medicines = snapshot.medicines }
        if waterMotivations != snapshot.waterMotivations { changes.waterMotivations = snapshot.waterMotivations }
        if medicineRewards != snapshot.medicineRewards { changes.medicineRewards = snapshot.medicineRewards }

        let encoded = try JSONEncoder().encode(changes)
        guard var fields = try JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              !fields.isEmpty else { return [:] }
        fields["updatedAt"] = Date().timeIntervalSinceReferenceDate
        return fields
    }
}

/// Brings two devices together. `base` is what this device and the server last had
/// in common, so only what was done here since then is added to the server's copy.
nonisolated enum ReminderMerge {
    static func merge(
        local: ReminderSnapshot,
        base: ReminderSnapshot?,
        server: CloudReminderState
    ) -> ReminderSnapshot {
        let base = base ?? ReminderSnapshot()
        var result = local
        if let theirs = server.waterSettings {
            result.waterSettings = water(local.waterSettings, base.waterSettings, theirs)
        }
        if let theirs = server.medicines {
            result.medicines = medicines(local.medicines, base.medicines, theirs)
        }
        if let theirs = server.waterMotivations, local.waterMotivations == base.waterMotivations {
            result.waterMotivations = theirs
        }
        if let theirs = server.medicineRewards {
            result.medicineRewards = medicineLog(local.medicineRewards, base.medicineRewards, theirs)
        }
        return result
    }

    private static func isToday(_ date: Date) -> Bool {
        Calendar.current.isDateInToday(date)
    }

    /// The server's total and what was added (or taken back) here.
    private static func sum(_ ours: Int, _ base: Int, _ theirs: Int) -> Int {
        max(0, theirs + ours - base)
    }

    private static func water(_ ours: WaterSettings, _ base: WaterSettings, _ theirs: WaterSettings) -> WaterSettings {
        var result = theirs
        if !ours.hasSamePlan(as: base) {
            result.isEnabled = ours.isEnabled
            result.intervalMinutes = ours.intervalMinutes
            result.startTime = ours.startTime
            result.endTime = ours.endTime
            result.dailyGoalLiters = ours.dailyGoalLiters
        }
        // An older version on another device saves without the bottle; that is no choice.
        if ours.chosenContainer != base.chosenContainer || theirs.chosenContainer == nil {
            result.chosenContainer = ours.chosenContainer
        }

        // A count from another day says nothing about today.
        func drunk(_ settings: WaterSettings) -> Int {
            isToday(settings.lastLogDate) ? settings.millilitresToday : 0
        }
        if drunk(ours) != drunk(base) {
            result.millilitresToday = sum(drunk(ours), drunk(base), drunk(theirs))
            result.lastLogDate = max(ours.lastLogDate, theirs.lastLogDate)
        }
        return result
    }

    private static func medicines(
        _ ours: [MedicineReminder],
        _ base: [MedicineReminder],
        _ theirs: [MedicineReminder]
    ) -> [MedicineReminder] {
        func find(_ medicine: MedicineReminder, in list: [MedicineReminder]) -> MedicineReminder? {
            list.first { $0.id == medicine.id }
        }

        var result: [MedicineReminder] = theirs.compactMap { medicine in
            let known = find(medicine, in: base)
            // Gone here but known before: it was deleted on this device.
            guard let own = find(medicine, in: ours) else { return known == nil ? medicine : nil }
            return own == known ? medicine : own
        }
        for own in ours where find(own, in: theirs) == nil {
            // Unchanged and gone there: it was deleted on another device.
            if find(own, in: base) != own { result.append(own) }
        }
        return result
    }

    private static func medicineLog(
        _ ours: MedicineRewardState,
        _ base: MedicineRewardState,
        _ theirs: MedicineRewardState
    ) -> MedicineRewardState {
        var result = theirs
        result.totalTookActions = sum(ours.totalTookActions, base.totalTookActions, theirs.totalTookActions)
        result.totalSkippedActions = sum(ours.totalSkippedActions, base.totalSkippedActions, theirs.totalSkippedActions)

        func today(_ state: MedicineRewardState) -> (took: Int, skipped: Int) {
            isToday(state.lastActionDate) ? (state.todayTookActions, state.todaySkippedActions) : (0, 0)
        }
        let (own, known, other) = (today(ours), today(base), today(theirs))
        if own != known {
            result.todayTookActions = sum(own.took, known.took, other.took)
            result.todaySkippedActions = sum(own.skipped, known.skipped, other.skipped)
            result.lastActionDate = max(ours.lastActionDate, theirs.lastActionDate)
        }
        return result
    }
}

nonisolated extension WaterSettings {
    /// Everything but the bottle and today's amount. The times only carry an hour and a minute.
    func hasSamePlan(as other: WaterSettings) -> Bool {
        func minutes(_ date: Date) -> DateComponents {
            Calendar.current.dateComponents([.hour, .minute], from: date)
        }
        return isEnabled == other.isEnabled
            && intervalMinutes == other.intervalMinutes
            && dailyGoalLiters == other.dailyGoalLiters
            && minutes(startTime) == minutes(other.startTime)
            && minutes(endTime) == minutes(other.endTime)
    }
}
