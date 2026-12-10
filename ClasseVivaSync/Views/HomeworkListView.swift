import SwiftUI

struct HomeworkListView: View {
    @EnvironmentObject private var syncManager: SyncManager

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        formatter.dateFormat = "EEE d MMM • HH:mm"
        return formatter
    }()

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.unitsStyle = .short
        return formatter
    }()

    var body: some View {
        NavigationStack {
            List {
                statusSection
                if !syncManager.calendarPermissionGranted || !syncManager.reminderPermissionGranted {
                    permissionsSection
                }
                if let error = syncManager.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
                homeworkSection
            }
            .navigationTitle("Compiti ClasseViva")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await syncManager.syncNow(sendNotificationsForNew: false)
                        }
                    } label: {
                        if syncManager.isSyncing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(syncManager.isSyncing)
                }
            }
            .refreshable {
                await syncManager.syncNow(sendNotificationsForNew: false)
            }
        }
    }

    private var statusSection: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(syncManager.session?.fullName ?? "Studente")
                        .font(.headline)

                    if let lastSync = syncManager.lastSyncDate {
                        Text("Ultimo agg.: \(Self.relativeFormatter.localizedString(for: lastSync, relativeTo: Date()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Non ancora sincronizzato")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let summary = syncManager.lastSyncSummary {
                        Text(summary)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button("Sincronizza") {
                    Task {
                        await syncManager.syncNow(sendNotificationsForNew: false)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
                .disabled(syncManager.isSyncing)
            }
            .padding(.vertical, 4)
        }
    }

    private var permissionsSection: some View {
        Section("Permessi Apple richiesti") {
            VStack(alignment: .leading, spacing: 10) {
                if !syncManager.calendarPermissionGranted {
                    Label("Accesso ad Apple Calendario mancante", systemImage: "calendar.badge.exclamationmark")
                        .foregroundStyle(.orange)
                        .font(.subheadline)
                }
                if !syncManager.reminderPermissionGranted {
                    Label("Accesso ad Apple Promemoria mancante", systemImage: "checklist.unchecked")
                        .foregroundStyle(.orange)
                        .font(.subheadline)
                }
                Button("Concedi permessi") {
                    Task {
                        await syncManager.requestApplePermissions()
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(.vertical, 4)
        }
    }

    private var homeworkSection: some View {
        Section("Prossimi compiti (\(syncManager.items.count))") {
            if syncManager.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(.green)
                    Text("Nessun compito trovato nell'intervallo selezionato.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                ForEach(syncManager.items) { item in
                    HomeworkRowView(
                        item: item,
                        record: syncManager.syncedRecords[item.evtId],
                        dateTimeFormatter: Self.dateTimeFormatter
                    )
                }
            }
        }
    }
}

private struct HomeworkRowView: View {
    let item: AgendaItem
    let record: SyncedRecord?
    let dateTimeFormatter: DateFormatter

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(item.formattedSubject)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                if let begin = item.beginDate {
                    Text(dateTimeFormatter.string(from: begin))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.12))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }
            }

            Label("Prof. \(item.formattedTeacher)", systemImage: "person.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !item.cleanedNotes.isEmpty {
                Text(item.cleanedNotes)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                SyncBadge(
                    title: "Calendario",
                    systemImage: "calendar",
                    isSynced: record?.calendarEventId != nil
                )
                SyncBadge(
                    title: "Promemoria",
                    systemImage: "checklist",
                    isSynced: record?.reminderId != nil
                )
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }
}

private struct SyncBadge: View {
    let title: String
    let systemImage: String
    let isSynced: Bool

    var body: some View {
        Label(title, systemImage: isSynced ? "\(systemImage)" : systemImage)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(isSynced ? Color.green.opacity(0.14) : Color.gray.opacity(0.14))
            .foregroundStyle(isSynced ? .green : .secondary)
            .clipShape(Capsule())
    }
}
