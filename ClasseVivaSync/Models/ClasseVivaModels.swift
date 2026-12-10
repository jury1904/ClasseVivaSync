import Foundation

// MARK: - ClasseViva API Models

struct LoginRequest: Codable {
    let ident: String?
    let pass: String
    let uid: String
}

struct LoginResponse: Codable {
    let ident: String?
    let firstName: String?
    let lastName: String?
    let token: String?
    let release: String?
    let expire: String?
    let choices: [LoginChoice]?
}

struct LoginChoice: Codable, Identifiable {
    let ident: String
    let name: String?
    let school: String?

    var id: String { ident }
}

struct AgendaResponse: Codable {
    let agenda: [AgendaItem]
}

struct AgendaItem: Codable, Identifiable, Hashable {
    let evtId: Int
    let evtCode: String
    let evtDatetimeBegin: String
    let evtDatetimeEnd: String
    let isFullDay: Bool
    let notes: String
    let authorName: String
    let classDesc: String?
    let subjectId: Int?
    let subjectDesc: String?
    let homeworkId: Int?
    let itemType: String?

    var id: Int { evtId }

    var isHomework: Bool {
        evtCode.uppercased() == "AGHW"
            || homeworkId != nil
            || (itemType?.localizedCaseInsensitiveContains("compit") ?? false)
    }

    var formattedSubject: String {
        let raw = (subjectDesc ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            return isHomework ? "Compito" : "Agenda"
        }
        return raw.localizedCapitalized
    }

    var formattedTeacher: String {
        let raw = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            return "Docente non specificato"
        }
        return raw.localizedCapitalized
    }

    var cleanedNotes: String {
        notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var beginDate: Date? {
        ClasseVivaDateParser.parse(evtDatetimeBegin)
    }

    var endDate: Date? {
        ClasseVivaDateParser.parse(evtDatetimeEnd)
    }

    var contentFingerprint: String {
        "\(evtCode)|\(evtDatetimeBegin)|\(evtDatetimeEnd)|\(isFullDay)|\(notes)|\(authorName)|\(subjectDesc ?? "")|\(itemType ?? "")"
    }

    private enum CodingKeys: String, CodingKey {
        case evtId
        case evtCode
        case evtDatetimeBegin
        case evtDatetimeEnd
        case evtDate
        case isFullDay
        case isAllDay
        case notes
        case authorName
        case classDesc
        case subjectId
        case subjectDesc
        case homeworkId
        case itemType = "type"
    }

    init(
        evtId: Int,
        evtCode: String,
        evtDatetimeBegin: String,
        evtDatetimeEnd: String,
        isFullDay: Bool,
        notes: String,
        authorName: String,
        classDesc: String?,
        subjectId: Int?,
        subjectDesc: String?,
        homeworkId: Int?,
        itemType: String? = nil
    ) {
        self.evtId = evtId
        self.evtCode = evtCode
        self.evtDatetimeBegin = evtDatetimeBegin
        self.evtDatetimeEnd = evtDatetimeEnd
        self.isFullDay = isFullDay
        self.notes = notes
        self.authorName = authorName
        self.classDesc = classDesc
        self.subjectId = subjectId
        self.subjectDesc = subjectDesc
        self.homeworkId = homeworkId
        self.itemType = itemType
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.evtId = Self.decodeIntOrString(c, key: .evtId) ?? 0
        self.evtCode = (try? c.decodeIfPresent(String.self, forKey: .evtCode)) ?? ""

        let begin = (try? c.decodeIfPresent(String.self, forKey: .evtDatetimeBegin))
            ?? (try? c.decodeIfPresent(String.self, forKey: .evtDate))
            ?? ""
        self.evtDatetimeBegin = begin
        self.evtDatetimeEnd = (try? c.decodeIfPresent(String.self, forKey: .evtDatetimeEnd)) ?? begin

        if let full = try? c.decodeIfPresent(Bool.self, forKey: .isFullDay) {
            self.isFullDay = full
        } else if let fullInt = try? c.decodeIfPresent(Int.self, forKey: .isFullDay) {
            self.isFullDay = fullInt != 0
        } else if let allDay = try? c.decodeIfPresent(Bool.self, forKey: .isAllDay) {
            self.isFullDay = allDay
        } else if let allDayInt = try? c.decodeIfPresent(Int.self, forKey: .isAllDay) {
            self.isFullDay = allDayInt != 0
        } else {
            self.isFullDay = false
        }

        self.notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        self.authorName = (try? c.decodeIfPresent(String.self, forKey: .authorName)) ?? ""
        self.classDesc = try? c.decodeIfPresent(String.self, forKey: .classDesc)
        self.subjectId = Self.decodeIntOrString(c, key: .subjectId)
        self.subjectDesc = try? c.decodeIfPresent(String.self, forKey: .subjectDesc)
        self.homeworkId = Self.decodeIntOrString(c, key: .homeworkId)
        self.itemType = try? c.decodeIfPresent(String.self, forKey: .itemType)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(evtId, forKey: .evtId)
        try c.encode(evtCode, forKey: .evtCode)
        try c.encode(evtDatetimeBegin, forKey: .evtDatetimeBegin)
        try c.encode(evtDatetimeEnd, forKey: .evtDatetimeEnd)
        try c.encode(isFullDay, forKey: .isFullDay)
        try c.encode(notes, forKey: .notes)
        try c.encode(authorName, forKey: .authorName)
        try c.encodeIfPresent(classDesc, forKey: .classDesc)
        try c.encodeIfPresent(subjectId, forKey: .subjectId)
        try c.encodeIfPresent(subjectDesc, forKey: .subjectDesc)
        try c.encodeIfPresent(homeworkId, forKey: .homeworkId)
        try c.encodeIfPresent(itemType, forKey: .itemType)
    }

    private static func decodeIntOrString(_ container: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> Int? {
        if let intValue = try? container.decodeIfPresent(Int.self, forKey: key) {
            return intValue
        }
        if let strValue = try? container.decodeIfPresent(String.self, forKey: key) {
            return Int(strValue.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }
}

enum ClasseVivaDateParser {
    private static let isoWithTimeZone: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let localDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()

    private static let dateOnly: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let apiDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()

    static func parse(_ string: String) -> Date? {
        if let date = isoWithTimeZone.date(from: string) {
            return date
        }
        if let date = isoStandard.date(from: string) {
            return date
        }
        if let date = localDateTime.date(from: string) {
            return date
        }
        return dateOnly.date(from: string)
    }

    static func apiDayString(from date: Date) -> String {
        apiDayFormatter.string(from: date)
    }
}

// MARK: - App Sync Models

struct SyncedRecord: Codable, Identifiable {
    let evtId: Int
    var calendarEventId: String?
    var reminderId: String?
    var fingerprint: String
    var lastSyncedAt: Date
    var title: String
    var subject: String
    var teacher: String
    var scheduledDate: Date

    var id: Int { evtId }
}

struct SyncSettings: Codable {
    var selectedCalendarId: String?
    var selectedReminderListId: String?
    var includeAgendaNotes: Bool = true
    var notifyOnNewHomework: Bool = true
    var defaultFullDayHour: Int = 15
    var defaultFullDayMinute: Int = 0
    var defaultDurationMinutes: Int = 60
    var reminderMinutesBefore: Int = 0
    var daysAheadToFetch: Int = 30
}

struct StudentSession: Codable {
    let uid: String
    let ident: String
    let studentId: String
    let fullName: String
    var token: String
    var tokenExpireDate: Date?
}
