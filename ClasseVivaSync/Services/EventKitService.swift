import EventKit
import Foundation

enum EventKitServiceError: LocalizedError {
    case calendarAccessDenied
    case reminderAccessDenied
    case noWritableCalendar
    case noWritableReminderList

    var errorDescription: String? {
        switch self {
        case .calendarAccessDenied:
            return "Permesso per Apple Calendario negato. Abilitalo in Impostazioni > Privacy."
        case .reminderAccessDenied:
            return "Permesso per Apple Promemoria negato. Abilitalo in Impostazioni > Privacy."
        case .noWritableCalendar:
            return "Nessun calendario modificabile trovato su questo iPhone."
        case .noWritableReminderList:
            return "Nessuna lista Promemoria modificabile trovata su questo iPhone."
        }
    }
}

final class EventKitService {
    static let shared = EventKitService()

    let store = EKEventStore()
    private let calendar = Calendar(identifier: .gregorian)

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "dd/MM/yyyy 'alle' HH:mm"
        return formatter
    }()

    private init() {}

    var hasCalendarAccess: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status == .fullAccess
    }

    var hasReminderAccess: Bool {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        return status == .fullAccess
    }

    func requestPermissions() async throws -> (calendar: Bool, reminders: Bool) {
        let calendarGranted = try await store.requestFullAccessToEvents()
        let remindersGranted = try await store.requestFullAccessToReminders()
        return (calendarGranted, remindersGranted)
    }

    func availableCalendars() -> [EKCalendar] {
        store.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func availableReminderLists() -> [EKCalendar] {
        store.calendars(for: .reminder)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func targetCalendar(preferredId: String?) -> EKCalendar? {
        let calendars = availableCalendars()
        if let preferredId, let match = calendars.first(where: { $0.calendarIdentifier == preferredId }) {
            return match
        }
        return store.defaultCalendarForNewEvents ?? calendars.first
    }

    func targetReminderList(preferredId: String?) -> EKCalendar? {
        let lists = availableReminderLists()
        if let preferredId, let match = lists.first(where: { $0.calendarIdentifier == preferredId }) {
            return match
        }
        return store.defaultCalendarForNewReminders() ?? lists.first
    }

    func syncHomeworkItem(
        _ item: AgendaItem,
        existingRecord: SyncedRecord?,
        settings: SyncSettings
    ) throws -> SyncedRecord {
        guard hasCalendarAccess else {
            throw EventKitServiceError.calendarAccessDenied
        }
        guard hasReminderAccess else {
            throw EventKitServiceError.reminderAccessDenied
        }
        guard let targetCal = targetCalendar(preferredId: settings.selectedCalendarId) else {
            throw EventKitServiceError.noWritableCalendar
        }
        guard let targetList = targetReminderList(preferredId: settings.selectedReminderListId) else {
            throw EventKitServiceError.noWritableReminderList
        }

        let dates = resolveStartAndEndDates(for: item, settings: settings)
        let timeLabel = formatTimeLabel(start: dates.start, end: dates.end, isExplicitTime: dates.hasExplicitTime)
        let sharedBody = buildDetailsBody(for: item, timeLabel: timeLabel)

        // 1. Create or update Apple Calendar Event
        let event: EKEvent
        if let eventId = existingRecord?.calendarEventId,
           let existingEvent = store.event(withIdentifier: eventId) {
            event = existingEvent
        } else {
            event = EKEvent(eventStore: store)
        }

        event.calendar = targetCal
        event.title = "\(item.formattedSubject) (\(timeLabel)) — Prof. \(item.formattedTeacher)"
        event.location = "Prof. \(item.formattedTeacher) • ClasseViva"
        event.startDate = dates.start
        event.endDate = dates.end
        event.isAllDay = false
        event.notes = sharedBody

        if event.alarms?.isEmpty ?? true {
            event.addAlarm(EKAlarm(relativeOffset: -30 * 60))
        }

        try store.save(event, span: .thisEvent, commit: false)

        // 2. Create or update Apple Reminder
        let reminder: EKReminder
        if let reminderId = existingRecord?.reminderId,
           let existingReminder = store.calendarItem(withIdentifier: reminderId) as? EKReminder {
            reminder = existingReminder
        } else {
            reminder = EKReminder(eventStore: store)
        }

        reminder.calendar = targetList
        reminder.title = "\(item.formattedSubject) (\(timeLabel)) — Prof. \(item.formattedTeacher)"
        reminder.notes = sharedBody

        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: dates.start)
        components.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        reminder.dueDateComponents = components

        reminder.alarms?.forEach { reminder.removeAlarm($0) }
        let alarmDate = dates.start.addingTimeInterval(TimeInterval(-settings.reminderMinutesBefore * 60))
        reminder.addAlarm(EKAlarm(absoluteDate: alarmDate))

        try store.save(reminder, commit: false)
        try store.commit()

        return SyncedRecord(
            evtId: item.evtId,
            calendarEventId: event.eventIdentifier,
            reminderId: reminder.calendarItemIdentifier,
            fingerprint: item.contentFingerprint,
            lastSyncedAt: Date(),
            title: item.cleanedNotes.isEmpty ? item.formattedSubject : item.cleanedNotes,
            subject: item.formattedSubject,
            teacher: item.formattedTeacher,
            scheduledDate: dates.start
        )
    }

    private func resolveStartAndEndDates(
        for item: AgendaItem,
        settings: SyncSettings
    ) -> (start: Date, end: Date, hasExplicitTime: Bool) {
        let rawStart = item.beginDate ?? Date()
        let rawEnd = item.endDate

        let startComps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: rawStart)
        let isMidnight = (startComps.hour ?? 0) == 0 && (startComps.minute ?? 0) == 0

        if item.isFullDay || isMidnight {
            var adjusted = startComps
            adjusted.hour = settings.defaultFullDayHour
            adjusted.minute = settings.defaultFullDayMinute
            let start = calendar.date(from: adjusted) ?? rawStart
            let end = start.addingTimeInterval(TimeInterval(settings.defaultDurationMinutes * 60))
            return (start, end, false)
        }

        let end: Date
        if let rawEnd, rawEnd > rawStart {
            end = rawEnd
        } else {
            end = rawStart.addingTimeInterval(TimeInterval(settings.defaultDurationMinutes * 60))
        }
        return (rawStart, end, true)
    }

    private func formatTimeLabel(start: Date, end: Date, isExplicitTime: Bool) -> String {
        let startText = Self.timeFormatter.string(from: start)
        let endText = Self.timeFormatter.string(from: end)
        if isExplicitTime && end > start {
            return "\(startText)-\(endText)"
        }
        return startText
    }

    private func buildDetailsBody(for item: AgendaItem, timeLabel: String) -> String {
        var lines: [String] = [
            "Materia: \(item.formattedSubject)",
            "Prof.: \(item.formattedTeacher)",
            "Ora: \(timeLabel)"
        ]

        if let begin = item.beginDate {
            lines.append("Data: \(Self.dateTimeFormatter.string(from: begin))")
        }

        if !item.cleanedNotes.isEmpty {
            lines.append("")
            lines.append("Compito:")
            lines.append(item.cleanedNotes)
        }

        lines.append("")
        lines.append("Sincronizzato da ClasseViva (ID \(item.evtId))")
        return lines.joined(separator: "\n")
    }
}
