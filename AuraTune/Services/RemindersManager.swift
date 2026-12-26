import Foundation
import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore

// MARK: - Water Settings
nonisolated struct WaterSettings: Codable, Equatable {
    var isEnabled: Bool = false
    var intervalMinutes: Int = 60
    var startTime: Date = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    var endTime: Date = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: Date()) ?? Date()
    /// User-selected daily water goal in liters (e.g. 2.0 = 2 litres)
    var dailyGoalLiters: Double = 2.0
    var millilitresToday: Int = 0
    var lastLogDate: Date = Date.distantPast
    /// What was chosen to drink from; nil until then, and in what older versions saved.
    var chosenContainer: WaterContainer?

    var container: WaterContainer { chosenContainer ?? WaterContainer() }

    /// 1 glass = 250 ml = 0.25 L
    var dailyGoalGlasses: Int { max(1, Int((dailyGoalLiters / 0.25).rounded())) }
    var dailyGoalMillilitres: Int { dailyGoalGlasses * WaterContainer.glassMillilitres }
    /// A little more than the goal may be logged, then it is most likely a mistake.
    var maximumMillilitres: Int { dailyGoalMillilitres + max(1250, 2 * container.millilitres) }
    var litersToday: Double { Double(millilitresToday) / 1000 }

    /// Today's amount in glasses, for friends, the watch and older versions. It only
    /// reaches the goal when the goal itself is reached.
    var glassesToday: Int {
        let glasses = Int((Double(millilitresToday) / Double(WaterContainer.glassMillilitres)).rounded())
        return millilitresToday < dailyGoalMillilitres ? min(glasses, dailyGoalGlasses - 1) : glasses
    }

    func canLog(_ millilitres: Int) -> Bool {
        millilitresToday + millilitres <= maximumMillilitres
    }

    /// The minutes of the day at which a reminder arrives. When there is no room for
    /// all of them, they are thinned out evenly instead of ending early.
    func reminderMinutes(limit: Int) -> [Int] {
        func minutes(_ date: Date) -> Int {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
        let (start, end) = (minutes(startTime), minutes(endTime))
        guard isEnabled, start <= end, limit > 0 else { return [] }

        let all = Array(stride(from: start, through: end, by: max(15, intervalMinutes)))
        guard all.count > limit else { return all }
        return (0..<limit).map { all[$0 * all.count / limit] }
    }
}

nonisolated extension WaterSettings {
    private enum CodingKeys: String, CodingKey {
        case isEnabled, intervalMinutes, startTime, endTime, dailyGoalLiters
        case glassesToday, millilitresToday, lastLogDate, chosenContainer
    }

    /// Older versions only know glasses, and leave the millilitres out when they save.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try values.decode(Bool.self, forKey: .isEnabled),
            intervalMinutes: try values.decode(Int.self, forKey: .intervalMinutes),
            startTime: try values.decode(Date.self, forKey: .startTime),
            endTime: try values.decode(Date.self, forKey: .endTime),
            dailyGoalLiters: try values.decode(Double.self, forKey: .dailyGoalLiters),
            millilitresToday: try values.decodeIfPresent(Int.self, forKey: .millilitresToday)
                ?? values.decode(Int.self, forKey: .glassesToday) * WaterContainer.glassMillilitres,
            lastLogDate: try values.decode(Date.self, forKey: .lastLogDate),
            chosenContainer: try values.decodeIfPresent(WaterContainer.self, forKey: .chosenContainer)
        )
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(isEnabled, forKey: .isEnabled)
        try values.encode(intervalMinutes, forKey: .intervalMinutes)
        try values.encode(startTime, forKey: .startTime)
        try values.encode(endTime, forKey: .endTime)
        try values.encode(dailyGoalLiters, forKey: .dailyGoalLiters)
        try values.encode(glassesToday, forKey: .glassesToday)
        try values.encode(millilitresToday, forKey: .millilitresToday)
        try values.encode(lastLogDate, forKey: .lastLogDate)
        try values.encodeIfPresent(chosenContainer, forKey: .chosenContainer)
    }
}

nonisolated struct MedicineRewardState: Codable, Equatable {
    var todayTookActions: Int = 0
    var todaySkippedActions: Int = 0
    var totalTookActions: Int = 0
    var totalSkippedActions: Int = 0
    var lastActionDate: Date = Date.distantPast
}

// MARK: - Medicine Reminder
nonisolated struct MedicineReminder: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var dose: String
    var isEnabled: Bool = true
    var times: [Date]

    static func defaultTime() -> Date {
        Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    }
}

// MARK: - RemindersManager
@MainActor
final class RemindersManager: ObservableObject {
    static let shared = RemindersManager()

    @Published var waterSettings: WaterSettings = WaterSettings() {
        didSet {
            publishWidget()
            // The buttons of the reminders name the bottle.
            if waterSettings.container != oldValue.container {
                NotificationManager.shared.registerNotificationCategories()
            }
        }
    }
    @Published var hasSavedWaterSettings: Bool = false
    @Published var medicines: [MedicineReminder] = [] {
        didSet { publishWidget() }
    }
    @Published var waterMotivations: [String] = []
    @Published var medicineRewards: MedicineRewardState = MedicineRewardState()

    /// What was tapped on the widget and is already part of `waterSettings`.
    private var absorbedWater = WidgetStore.water?.absorbed ?? WidgetWaterLog()

    private let waterKey = "aura_waterSettings"
    private let medicineKey = "aura_medicineReminders"
    private let motivationsKey = "aura_waterMotivations"
    private let medicineRewardsKey = "aura_medicineRewards"
    private let motivationRefreshSuccessKey = "aura_waterMotivationsLastSuccess"
    private let motivationRefreshAttemptKey = "aura_waterMotivationsLastAttempt"
    private let motivationPromptVersionKey = "aura_waterMotivationsPromptVersion"
    private let currentMotivationPromptVersion = 2
    private let ownerKey = "aura_dataOwner"
    private let syncedKey = "aura_remindersSynced"
    private let defaults = UserDefaults.standard
    private let db = Firestore.firestore()
    private var cloudSyncTask: Task<Void, Never>?
    private var motivationRefreshTask: Task<Void, Never>?
    private var exchangeTask: Task<Void, Never>?
    private var exchangesAgain = false
    /// Set while the account is being deleted, so nothing brings its document back.
    private var isCloudSyncPaused = false

    /// The account this data belongs to. It keeps its data and its reminders after a
    /// log-out, until another account signs in.
    private var owner: String?

    private init() {
        owner = defaults.string(forKey: ownerKey)
        loadAll()

        let userID = Auth.auth().currentUser?.uid
        if let userID, userID != owner {
            handOver(to: userID)
        } else {
            startReminders()
        }
        observeAuthChanges()

        syncWithCloud()
    }

    // MARK: - Accounts

    /// Every account has its own copy on this device, so nobody sees, is reminded of
    /// or uploads what belongs to someone else.
    private func handOver(to userID: String) {
        // What was tapped on the widget until now belongs to the previous account.
        resetWaterIfNewDay()
        stopReminders()
        if owner == nil {
            // Saved before the copies were separate: it goes to the first account.
            let names = [
                waterKey, medicineKey, motivationsKey, medicineRewardsKey,
                motivationRefreshSuccessKey, motivationRefreshAttemptKey, motivationPromptVersionKey
            ]
            for name in names {
                guard let value = defaults.object(forKey: name) else { continue }
                if defaults.object(forKey: "\(name).\(userID)") == nil {
                    defaults.set(value, forKey: "\(name).\(userID)")
                }
                defaults.removeObject(forKey: name)
            }
            // Older versions uploaded everything at once, so none of this is new
            // to the server and it must not be added there a second time.
            if synced(of: userID) == nil {
                setSynced(snapshot(of: userID), of: userID)
            }
        }

        setOwner(userID)
        startReminders()
    }

    private func setOwner(_ userID: String?) {
        owner = userID
        defaults.set(userID, forKey: ownerKey)
        loadAll()
    }

    private func key(_ name: String) -> String {
        key(name, of: owner)
    }

    private func key(_ name: String, of account: String?) -> String {
        account.map { "\(name).\($0)" } ?? name
    }

    private func startReminders() {
        refreshAllReminderSchedules()
    }

    private func stopReminders() {
        cloudSyncTask?.cancel()
        motivationRefreshTask?.cancel()
        NotificationManager.shared.cancelWaterReminders()
        for medicine in medicines {
            NotificationManager.shared.cancelMedicineReminders(id: medicine.id)
        }
    }

    /// Part of deleting an account: removes its document while it still may.
    func deleteCloudState(for userID: String) async throws {
        isCloudSyncPaused = true
        cloudSyncTask?.cancel()
        await exchangeTask?.value

        let document = cloudDocumentRef(userID: userID)
        do {
            try await document.delete()
        } catch {
            // The server may allow writing but not deleting. Then it is emptied.
            try await document.setData([:])
        }
    }

    /// The account could not be deleted after all; its reminders go up again.
    func resumeCloudSync() {
        isCloudSyncPaused = false
        syncWithCloud()
    }

    /// Part of deleting an account: its reminders stop and its data leaves the screen.
    func removeLocalData(of userID: String) {
        guard userID == owner else { return }
        stopReminders()
        setOwner(nil)
        isCloudSyncPaused = false
    }

    // MARK: - Water

    func saveWaterSettings(_ settings: WaterSettings) {
        var settings = settings
        // The draft was copied when the page opened; what was drunk since then stays.
        settings.millilitresToday = waterSettings.millilitresToday
        settings.lastLogDate = waterSettings.lastLogDate
        settings.chosenContainer = waterSettings.chosenContainer
        waterSettings = settings
        persistWater()
        hasSavedWaterSettings = true
        if settings.isEnabled {
            scheduleCurrentWaterReminders()
        } else {
            NotificationManager.shared.cancelWaterReminders()
        }
    }

    func chooseContainer(_ container: WaterContainer) {
        waterSettings.chosenContainer = container
        persistWater()
    }

    /// One whole bottle, or whatever was chosen to drink from.
    func logContainer() {
        logWater(waterSettings.container.millilitres)
    }

    /// A 250 ml glass, whatever was chosen to drink from.
    func logGlass() {
        logWater(WaterContainer.glassMillilitres)
    }

    func logWater(_ millilitres: Int) {
        resetWaterIfNewDay()
        guard waterSettings.canLog(millilitres) else { return }

        var settings = waterSettings
        settings.millilitresToday += millilitres
        settings.lastLogDate = Date()
        waterSettings = settings
        persistWater()
        NotificationManager.shared.cancelWaterSnooze()
    }

    func handleMedicineNotificationAction(tookMedicine: Bool) {
        resetMedicineRewardsIfNewDay()

        if tookMedicine {
            medicineRewards.todayTookActions += 1
            medicineRewards.totalTookActions += 1
        } else {
            medicineRewards.todaySkippedActions += 1
            medicineRewards.totalSkippedActions += 1
        }

        medicineRewards.lastActionDate = Date()
        persistMedicineRewards()
    }

    /// Everything on this device right now.
    var current: ReminderSnapshot {
        ReminderSnapshot(
            waterSettings: waterSettings,
            medicines: medicines,
            waterMotivations: waterMotivations,
            medicineRewards: medicineRewards
        )
    }

    /// Takes back only what one tap changed. The plan may have been saved since, and
    /// water from another device may have arrived.
    func undoWater(before: ReminderSnapshot, after: ReminderSnapshot) {
        let result = ReminderMerge.merge(local: before, base: after, server: CloudReminderState(current))
        waterSettings = result.waterSettings
        persistWater()
    }

    func resetWaterIfNewDay() {
        defer { absorbWidgetWater() }
        guard !Calendar.current.isDateInToday(waterSettings.lastLogDate) else { return }

        // Every device starts the day by itself, so these resets are not uploaded.
        // Sent as news, they would replace what another device logged last night.
        if waterSettings.millilitresToday != 0 {
            waterSettings.millilitresToday = 0
            persistWater(upload: false)
        }
    }

    /// Takes over what was added on the widget while the app was closed.
    private func absorbWidgetWater() {
        let log = WidgetStore.waterLog
        let new = log.millilitres(on: Date()) - absorbedWater.millilitres(on: Date())
        guard new > 0 else { return }

        absorbedWater = log
        var settings = waterSettings
        // The widget already stopped at the maximum it knew.
        settings.millilitresToday += new
        settings.lastLogDate = Date()
        waterSettings = settings
        persistWater()
        NotificationManager.shared.cancelWaterSnooze()
    }

    /// iOS keeps 64 pending notifications for the whole app. The week of daily songs,
    /// a test, a snoozed reminder and the medicines come first.
    var scheduledWaterMinutes: [Int] {
        let medicineCount = medicines.filter(\.isEnabled).map(\.times.count).reduce(0, +)
        return waterSettings.reminderMinutes(limit: max(6, 64 - 9 - medicineCount))
    }

    private func publishWidget() {
        WidgetPublisher.publish(waterSettings, reminderMinutes: scheduledWaterMinutes, absorbed: absorbedWater)
    }

    /// Fetches fresh AI water motivation messages and re-schedules notifications with them.
    func fetchAndRescheduleMotivations() async {
        if let motivationRefreshTask {
            await motivationRefreshTask.value
            return
        }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performWaterMotivationRefresh()
        }
        motivationRefreshTask = task
        await task.value
        motivationRefreshTask = nil
    }

    private func performWaterMotivationRefresh() async {
        let account = owner
        defaults.set(Date(), forKey: key(motivationRefreshAttemptKey))
        let lang = LanguageManager.shared.currentLanguage == "en" ? "English" : "Türkçe"
        let desiredCount = 18
        do {
            let msgs = try await GeminiService.shared.getWaterMotivationMessages(
                count: desiredCount,
                language: lang,
                dailyGoalLiters: waterSettings.dailyGoalLiters
            )
            guard account == owner else { return }
            waterMotivations = msgs
            defaults.set(Date(), forKey: key(motivationRefreshSuccessKey))
            defaults.set(
                currentMotivationPromptVersion,
                forKey: key(motivationPromptVersionKey)
            )
            persistMotivations()
            if waterSettings.isEnabled {
                scheduleCurrentWaterReminders()
            }
        } catch {
            print("[RemindersManager] Water motivations fetch failed: \(error)")
        }
    }

    // MARK: - Medicine

    func addMedicine(_ medicine: MedicineReminder) {
        medicines.append(medicine)
        persistMedicines()
        if medicine.isEnabled {
            NotificationManager.shared.scheduleMedicineReminders(medicine)
        }
    }

    func updateMedicine(_ medicine: MedicineReminder) {
        guard let idx = medicines.firstIndex(where: { $0.id == medicine.id }) else { return }
        medicines[idx] = medicine
        persistMedicines()
        scheduleOrCancelReminders(for: medicine)
    }

    private func scheduleOrCancelReminders(for medicine: MedicineReminder) {
        if medicine.isEnabled {
            NotificationManager.shared.scheduleMedicineReminders(medicine)
        } else {
            NotificationManager.shared.cancelMedicineReminders(id: medicine.id)
        }
    }

    func deleteMedicine(at offsets: IndexSet) {
        for idx in offsets {
            NotificationManager.shared.cancelMedicineReminders(id: medicines[idx].id)
        }
        medicines.remove(atOffsets: offsets)
        persistMedicines()
    }

    func toggleMedicine(_ medicine: MedicineReminder) {
        var updated = medicine
        updated.isEnabled.toggle()
        updateMedicine(updated)
    }

    /// Runs whenever the app opens or closes, which is also when a new day shows up.
    func refreshAllReminderSchedules() {
        resetWaterIfNewDay()
        resetMedicineRewardsIfNewDay()

        if waterSettings.isEnabled {
            scheduleCurrentWaterReminders()
            refreshWaterMotivationsIfNeeded()
        } else {
            NotificationManager.shared.cancelWaterReminders()
        }

        medicines.forEach(scheduleOrCancelReminders)
        // The app language may have changed.
        publishWidget()
    }

    // MARK: - Persistence

    private func loadAll() {
        hasSavedWaterSettings = defaults.data(forKey: key(waterKey)) != nil
        show(snapshot(of: owner))
    }

    private func show(_ snapshot: ReminderSnapshot) {
        waterSettings = snapshot.waterSettings
        medicines = snapshot.medicines
        waterMotivations = snapshot.waterMotivations
        medicineRewards = snapshot.medicineRewards
    }

    /// What this device keeps for an account.
    private func snapshot(of account: String?) -> ReminderSnapshot {
        ReminderSnapshot(
            waterSettings: stored(waterKey, of: account) ?? WaterSettings(),
            medicines: stored(medicineKey, of: account) ?? [],
            waterMotivations: stored(motivationsKey, of: account) ?? [],
            medicineRewards: stored(medicineRewardsKey, of: account) ?? MedicineRewardState()
        )
    }

    private func store(_ snapshot: ReminderSnapshot, of account: String) {
        store(snapshot.waterSettings, waterKey, of: account)
        store(snapshot.medicines, medicineKey, of: account)
        store(snapshot.waterMotivations, motivationsKey, of: account)
        store(snapshot.medicineRewards, medicineRewardsKey, of: account)
    }

    private func stored<Value: Decodable>(_ name: String, of account: String?) -> Value? {
        defaults.data(forKey: key(name, of: account))
            .flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func store<Value: Encodable>(_ value: Value, _ name: String, of account: String?) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key(name, of: account))
    }

    /// What the server and this device last had in common. What differs from it was
    /// done here since; it is kept on disk, so an answer given just before iOS closes
    /// the app still goes up later.
    private func synced(of account: String) -> ReminderSnapshot? {
        stored(syncedKey, of: account)
    }

    private func setSynced(_ snapshot: ReminderSnapshot, of account: String) {
        store(snapshot, syncedKey, of: account)
    }

    private func persistWater(upload: Bool = true) {
        store(waterSettings, waterKey, of: owner)
        if upload { enqueueCloudSync() }
    }

    private func persistMedicines() {
        store(medicines, medicineKey, of: owner)
        enqueueCloudSync()
    }

    private func persistMedicineRewards(upload: Bool = true) {
        store(medicineRewards, medicineRewardsKey, of: owner)
        if upload { enqueueCloudSync() }
    }

    private func persistMotivations() {
        store(waterMotivations, motivationsKey, of: owner)
        enqueueCloudSync()
    }

    // MARK: - Cloud

    private func observeAuthChanges() {
        NotificationCenter.default.addObserver(
            forName: .firebaseAuthUserDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let userID = notification.userInfo?["userID"] as? String
            guard let userID, !userID.isEmpty else { return }

            Task { await self.open(userID) }
        }
    }

    private func open(_ userID: String) async {
        if userID != owner { handOver(to: userID) }
        syncWithCloud()
    }

    private func enqueueCloudSync() {
        // Answered after a log-out, it goes up at the next sign-in.
        guard let owner, Auth.auth().currentUser?.uid == owner else { return }
        cloudSyncTask?.cancel()
        cloudSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            self?.syncWithCloud()
        }
    }

    private func cloudDocumentRef(userID: String) -> DocumentReference {
        db.collection("user_states").document(userID)
    }

    /// Takes over what was done on other devices and sends what was done here.
    /// Called at every start and return to the app, and after every change.
    func syncWithCloud() {
        guard exchangeTask == nil else {
            exchangesAgain = true
            return
        }
        exchangeTask = Task {
            repeat {
                exchangesAgain = false
                await exchangeWithCloud()
            } while exchangesAgain
            exchangeTask = nil
        }
    }

    private func exchangeWithCloud() async {
        guard !isCloudSyncPaused, let account = owner,
              Auth.auth().currentUser?.uid == account else { return }
        let sent = snapshot(of: account)
        let known = synced(of: account)

        do {
            let merged = try await Self.exchange(
                sent,
                base: known,
                with: cloudDocumentRef(userID: account),
                in: db
            )

            // Something may have been logged here while this was on its way.
            let latest = snapshot(of: account)
            let result = ReminderMerge.merge(local: latest, base: sent, server: CloudReminderState(merged))
            setSynced(merged, of: account)
            if account == owner { hasSavedWaterSettings = true }
            guard result != latest else { return }

            store(result, of: account)
            guard account == owner else { return }
            takeOver(result)
        } catch {
            // Offline, for example. The next change or return to the app tries again.
            print("[RemindersManager] Cloud sync failed: \(error)")
        }
    }

    /// Merges on the server in one step. A transaction fails offline instead of
    /// waiting, so an old copy cannot arrive later and undo another device's changes.
    private nonisolated static func exchange(
        _ local: ReminderSnapshot,
        base: ReminderSnapshot?,
        with document: DocumentReference,
        in db: Firestore
    ) async throws -> ReminderSnapshot {
        let merged = try await db.runTransaction { transaction, failure in
            do {
                let data = try transaction.getDocument(document).data() ?? [:]
                let server = try CloudReminderState(document: data)
                let merged = ReminderMerge.merge(local: local, base: base, server: server)
                let changes = try server.changes(to: merged)
                if !changes.isEmpty {
                    // Each part replaces the one on the server; the others stay as they are.
                    transaction.setData(changes, forDocument: document, mergeFields: Array(changes.keys))
                }
                return merged
            } catch {
                failure?.pointee = error as NSError
                return nil
            }
        }
        guard let merged = merged as? ReminderSnapshot else { throw CocoaError(.coderInvalidValue) }
        return merged
    }

    private func takeOver(_ snapshot: ReminderSnapshot) {
        // What was removed on another device stops ringing here too.
        for medicine in medicines where !snapshot.medicines.contains(where: { $0.id == medicine.id }) {
            NotificationManager.shared.cancelMedicineReminders(id: medicine.id)
        }
        show(snapshot)
        startReminders()
    }

    private func resetMedicineRewardsIfNewDay() {
        guard !Calendar.current.isDateInToday(medicineRewards.lastActionDate) else { return }
        medicineRewards.todayTookActions = 0
        medicineRewards.todaySkippedActions = 0
        medicineRewards.lastActionDate = Date()
        persistMedicineRewards(upload: false)
    }

    private func scheduleCurrentWaterReminders() {
        NotificationManager.shared.scheduleWaterReminders(
            minutes: scheduledWaterMinutes,
            dailyGoalLiters: waterSettings.dailyGoalLiters,
            messages: waterMotivations
        )
    }

    private func refreshWaterMotivationsIfNeeded() {
        guard motivationRefreshTask == nil else { return }

        let now = Date()
        let lastSuccess = defaults.object(forKey: key(motivationRefreshSuccessKey)) as? Date
        let lastAttempt = defaults.object(forKey: key(motivationRefreshAttemptKey)) as? Date
        let needsMessages = waterMotivations.count < 6
        let needsQualityUpgrade = defaults.integer(forKey: key(motivationPromptVersionKey))
            < currentMotivationPromptVersion
        let isWeeklyRefreshDue = lastSuccess.map {
            now.timeIntervalSince($0) >= 7 * 24 * 60 * 60
        } ?? true
        let canRetry = lastAttempt.map {
            now.timeIntervalSince($0) >= 6 * 60 * 60
        } ?? true

        guard canRetry, needsMessages || needsQualityUpgrade || isWeeklyRefreshDue else { return }
        Task { await fetchAndRescheduleMotivations() }
    }
}
