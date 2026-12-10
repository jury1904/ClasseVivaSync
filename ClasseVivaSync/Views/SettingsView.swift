import EventKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var syncManager: SyncManager
    @State private var showResetConfirmation = false

    private var defaultTimeBinding: Binding<Date> {
        Binding(
            get: {
                var comps = DateComponents()
                comps.hour = syncManager.settings.defaultFullDayHour
                comps.minute = syncManager.settings.defaultFullDayMinute
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                syncManager.updateSettings {
                    $0.defaultFullDayHour = comps.hour ?? 15
                    $0.defaultFullDayMinute = comps.minute ?? 0
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Destinazioni Apple") {
                    if syncManager.availableCalendars.isEmpty {
                        Text("Permesso Calendario non concesso o nessun calendario disponibile")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Calendario", selection: Binding(
                            get: { syncManager.settings.selectedCalendarId ?? "" },
                            set: { newValue in
                                syncManager.updateSettings {
                                    $0.selectedCalendarId = newValue.isEmpty ? nil : newValue
                                }
                            }
                        )) {
                            Text("Predefinito").tag("")
                            ForEach(syncManager.availableCalendars, id: \.calendarIdentifier) { cal in
                                Text(cal.title).tag(cal.calendarIdentifier)
                            }
                        }
                    }

                    if syncManager.availableReminderLists.isEmpty {
                        Text("Permesso Promemoria non concesso o nessuna lista disponibile")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Lista Promemoria", selection: Binding(
                            get: { syncManager.settings.selectedReminderListId ?? "" },
                            set: { newValue in
                                syncManager.updateSettings {
                                    $0.selectedReminderListId = newValue.isEmpty ? nil : newValue
                                }
                            }
                        )) {
                            Text("Predefinita").tag("")
                            ForEach(syncManager.availableReminderLists, id: \.calendarIdentifier) { list in
                                Text(list.title).tag(list.calendarIdentifier)
                            }
                        }
                    }
                }

                Section("Orario e Filtri") {
                    DatePicker(
                        "Ora predefinita (compiti senza orario)",
                        selection: defaultTimeBinding,
                        displayedComponents: .hourAndMinute
                    )

                    Picker("Durata evento in Calendario", selection: Binding(
                        get: { syncManager.settings.defaultDurationMinutes },
                        set: { value in syncManager.updateSettings { $0.defaultDurationMinutes = value } }
                    )) {
                        Text("30 minuti").tag(30)
                        Text("1 ora").tag(60)
                        Text("2 ore").tag(120)
                    }

                    Picker("Intervallo futuro", selection: Binding(
                        get: { syncManager.settings.daysAheadToFetch },
                        set: { value in syncManager.updateSettings { $0.daysAheadToFetch = value } }
                    )) {
                        Text("14 giorni").tag(14)
                        Text("30 giorni").tag(30)
                        Text("60 giorni").tag(60)
                    }

                    Toggle("Includi anche annotazioni Agenda (AGNT)", isOn: Binding(
                        get: { syncManager.settings.includeAgendaNotes },
                        set: { value in syncManager.updateSettings { $0.includeAgendaNotes = value } }
                    ))

                    Toggle("Notifica iPhone per nuovi compiti", isOn: Binding(
                        get: { syncManager.settings.notifyOnNewHomework },
                        set: { value in syncManager.updateSettings { $0.notifyOnNewHomework = value } }
                    ))
                }

                Section("Sincronizzazione") {
                    Button("Aggiorna permessi e liste Apple") {
                        Task {
                            await syncManager.requestApplePermissions()
                        }
                    }

                    Button("Risincronizza tutto da zero", role: .destructive) {
                        showResetConfirmation = true
                    }
                }

                Section("Account Studente") {
                    if let session = syncManager.session {
                        LabeledContent("Studente", value: session.fullName)
                        LabeledContent("Codice utente", value: session.uid)
                    }

                    Button("Disconnetti account", role: .destructive) {
                        syncManager.logout()
                    }
                }
            }
            .navigationTitle("Impostazioni")
            .alert("Risincronizzare tutto?", isPresented: $showResetConfirmation) {
                Button("Annulla", role: .cancel) {}
                Button("Risincronizza", role: .destructive) {
                    Task {
                        await syncManager.resetSyncHistoryAndResync()
                    }
                }
            } message: {
                Text("Ricontrolla tutti i compiti e aggiorna/ricrea eventuali eventi o promemoria mancanti.")
            }
        }
    }
}
