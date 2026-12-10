import Foundation

final class SyncStore {
    static let shared = SyncStore()

    private let recordsKey = "classeviva_synced_records_v1"
    private let settingsKey = "classeviva_sync_settings_v2"
    private let sessionKey = "classeviva_student_session_v1"
    private let lastSyncDateKey = "classeviva_last_sync_date_v1"

    private let defaults = UserDefaults.standard
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private init() {}

    func loadRecords() -> [Int: SyncedRecord] {
        guard let data = defaults.data(forKey: recordsKey),
              let list = try? decoder.decode([SyncedRecord].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.evtId, $0) })
    }

    func saveRecords(_ records: [Int: SyncedRecord]) {
        let sorted = records.values.sorted { $0.scheduledDate < $1.scheduledDate }
        if let data = try? encoder.encode(sorted) {
            defaults.set(data, forKey: recordsKey)
        }
    }

    func clearRecords() {
        defaults.removeObject(forKey: recordsKey)
        defaults.removeObject(forKey: lastSyncDateKey)
    }

    func loadSettings() -> SyncSettings {
        guard let data = defaults.data(forKey: settingsKey),
              let settings = try? decoder.decode(SyncSettings.self, from: data) else {
            return SyncSettings()
        }
        return settings
    }

    func saveSettings(_ settings: SyncSettings) {
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: settingsKey)
        }
    }

    func loadSession() -> StudentSession? {
        guard let data = defaults.data(forKey: sessionKey),
              let session = try? decoder.decode(StudentSession.self, from: data) else {
            return nil
        }
        return session
    }

    func saveSession(_ session: StudentSession?) {
        if let session, let data = try? encoder.encode(session) {
            defaults.set(data, forKey: sessionKey)
        } else {
            defaults.removeObject(forKey: sessionKey)
        }
    }

    func loadLastSyncDate() -> Date? {
        defaults.object(forKey: lastSyncDateKey) as? Date
    }

    func saveLastSyncDate(_ date: Date) {
        defaults.set(date, forKey: lastSyncDateKey)
    }
}
