import BackgroundTasks
import Combine
import EventKit
import Foundation
import UserNotifications

@MainActor
final class SyncManager: ObservableObject {
    static let shared = SyncManager()
    static let backgroundTaskIdentifier = "com.classevivasync.refresh"

    @Published var session: StudentSession?
    @Published var items: [AgendaItem] = []
    @Published var syncedRecords: [Int: SyncedRecord] = [:]
    @Published var settings: SyncSettings
    @Published var isSyncing = false
    @Published var isLoggingIn = false
    @Published var lastSyncDate: Date?
    @Published var lastSyncSummary: String?
    @Published var errorMessage: String?

    @Published var calendarPermissionGranted = false
    @Published var reminderPermissionGranted = false
    @Published var availableCalendars: [EKCalendar] = []
    @Published var availableReminderLists: [EKCalendar] = []

    private let api = ClasseVivaAPI.shared
    private let eventKit = EventKitService.shared
    private let store = SyncStore.shared
    private let keychain = KeychainService.shared

    private init() {
        self.session = store.loadSession()
        self.syncedRecords = store.loadRecords()
        self.settings = store.loadSettings()
        self.lastSyncDate = store.loadLastSyncDate()
        refreshPermissionsAndLists()
    }

    func refreshPermissionsAndLists() {
        calendarPermissionGranted = eventKit.hasCalendarAccess
        reminderPermissionGranted = eventKit.hasReminderAccess
        if calendarPermissionGranted {
            availableCalendars = eventKit.availableCalendars()
        }
        if reminderPermissionGranted {
            availableReminderLists = eventKit.availableReminderLists()
        }
    }

    func requestApplePermissions() async {
        do {
            let result = try await eventKit.requestPermissions()
            calendarPermissionGranted = result.calendar
            reminderPermissionGranted = result.reminders
            refreshPermissionsAndLists()

            if settings.notifyOnNewHomework {
                _ = try? await UNUserNotificationCenter.current()
                    .requestAuthorization(options: [.alert, .sound, .badge])
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func login(uid: String, password: String) async {
        let trimmedUid = uid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUid.isEmpty, !password.isEmpty else {
            errorMessage = "Inserisci nome utente e password di ClasseViva."
            return
        }

        isLoggingIn = true
        errorMessage = nil

        do {
            let newSession = try await api.login(uid: trimmedUid, password: password)
            try keychain.saveCredentials(uid: trimmedUid, password: password, ident: newSession.ident)
            session = newSession
            store.saveSession(newSession)
            isLoggingIn = false

            await requestApplePermissions()
            await syncNow(sendNotificationsForNew: false)
            scheduleBackgroundRefresh()
        } catch {
            isLoggingIn = false
            errorMessage = error.localizedDescription
        }
    }

    func logout() {
        keychain.clearCredentials()
        store.saveSession(nil)
        session = nil
        items = []
        lastSyncSummary = nil
        errorMessage = nil
    }

    func updateSettings(_ update: (inout SyncSettings) -> Void) {
        update(&settings)
        store.saveSettings(settings)
    }

    func resetSyncHistoryAndResync() async {
        store.clearRecords()
        syncedRecords = [:]
        await syncNow(sendNotificationsForNew: false)
    }

    @discardableResult
    func syncNow(sendNotificationsForNew: Bool = true) async -> Bool {
        guard !isSyncing else { return false }
        guard let activeSession = await ensureValidSession() else {
            return false
        }

        isSyncing = true
        errorMessage = nil

        do {
            if !eventKit.hasCalendarAccess || !eventKit.hasReminderAccess {
                await requestApplePermissions()
            }

            let now = Date()
            let startDate = Calendar.current.date(byAdding: .day, value: -3, to: now) ?? now
            let endDate = Calendar.current.date(byAdding: .day, value: settings.daysAheadToFetch, to: now) ?? now

            let fetchedItems: [AgendaItem]
            do {
                fetchedItems = try await api.fetchAgenda(session: activeSession, from: startDate, to: endDate)
            } catch ClasseVivaAPIError.unauthorized {
                guard let refreshed = await refreshSessionFromKeychain() else {
                    throw ClasseVivaAPIError.unauthorized
                }
                fetchedItems = try await api.fetchAgenda(session: refreshed, from: startDate, to: endDate)
            }

            let filtered = fetchedItems
                .filter { settings.includeAgendaNotes ? true : $0.isHomework }
                .sorted { ($0.beginDate ?? .distantFuture) < ($1.beginDate ?? .distantFuture) }

            items = filtered

            var updatedRecords = syncedRecords
            var createdCount = 0
            var updatedCount = 0
            var newlyAddedItems: [AgendaItem] = []

            if eventKit.hasCalendarAccess && eventKit.hasReminderAccess {
                for item in filtered {
                    let existing = updatedRecords[item.evtId]
                    let calendarMissing = existing?.calendarEventId.flatMap { eventKit.store.event(withIdentifier: $0) } == nil
                    let reminderMissing = existing?.reminderId.flatMap { eventKit.store.calendarItem(withIdentifier: $0) } == nil

                    let needsSync = existing == nil
                        || existing?.fingerprint != item.contentFingerprint
                        || calendarMissing
                        || reminderMissing

                    if needsSync {
                        let record = try eventKit.syncHomeworkItem(
                            item,
                            existingRecord: existing,
                            settings: settings
                        )
                        updatedRecords[item.evtId] = record
                        if existing == nil {
                            createdCount += 1
                            newlyAddedItems.append(item)
                        } else {
                            updatedCount += 1
                        }
                    }
                }
            }

            syncedRecords = updatedRecords
            store.saveRecords(updatedRecords)

            let syncTime = Date()
            lastSyncDate = syncTime
            store.saveLastSyncDate(syncTime)

            if createdCount == 0 && updatedCount == 0 {
                lastSyncSummary = "Trovati \(fetchedItems.count) elementi in Agenda (\(filtered.count) mostrati)"
            } else {
                lastSyncSummary = "Aggiunti \(createdCount) nuovi, aggiornati \(updatedCount) (su \(fetchedItems.count) in Agenda)"
            }

            if sendNotificationsForNew && settings.notifyOnNewHomework && !newlyAddedItems.isEmpty {
                await sendNewHomeworkNotification(for: newlyAddedItems)
            }

            isSyncing = false
            return true
        } catch {
            isSyncing = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Background task scheduling can fail in Simulator; ignore safely.
        }
    }

    private func ensureValidSession() async -> StudentSession? {
        if let current = session {
            if let expire = current.tokenExpireDate, expire <= Date().addingTimeInterval(60) {
                return await refreshSessionFromKeychain()
            }
            return current
        }
        return await refreshSessionFromKeychain()
    }

    private func refreshSessionFromKeychain() async -> StudentSession? {
        guard let creds = keychain.loadCredentials() else {
            return nil
        }
        do {
            let refreshed = try await api.login(uid: creds.uid, password: creds.password, ident: creds.ident)
            session = refreshed
            store.saveSession(refreshed)
            return refreshed
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func sendNewHomeworkNotification(for newItems: [AgendaItem]) async {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        if newItems.count == 1, let first = newItems.first {
            content.title = "Nuovo compito: \(first.formattedSubject)"
            content.body = "Prof. \(first.formattedTeacher) — \(first.cleanedNotes)"
        } else {
            let subjects = Array(Set(newItems.map(\.formattedSubject))).prefix(3).joined(separator: ", ")
            content.title = "\(newItems.count) nuovi compiti su ClasseViva"
            content.body = "Materie: \(subjects). Aggiunti a Calendario e Promemoria."
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "classeviva-new-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }
}
