# ClasseViva Sync (App iOS)

App iOS nativa in SwiftUI che si collega al tuo account Studente **ClasseViva** (Gruppo Spaggiari) e sincronizza automaticamente i compiti assegnati dai docenti con **Apple Calendario** e **Apple Promemoria**.

## Funzionalità principali
- **Login Studente sicuro**: le credenziali vengono salvate nel **Portachiavi iOS (Keychain)** e il token di sessione viene rinnovato automaticamente alla scadenza.
- **Sincronizzazione doppia (Calendario + Promemoria)**:
  - Per ogni compito (`AGHW`, e opzionalmente anche annotazioni Agenda `AGNT`), crea automaticamente un **evento in Apple Calendario** e un **promemoria in Apple Promemoria**.
  - Sia nell'evento sia nel promemoria vengono riportati chiaramente **ora**, **materia**, **nome del prof** e il testo del compito.
- **Prevenzione duplicati & aggiornamenti**: se un docente modifica l'orario, la materia o la descrizione del compito, l'app aggiorna l'evento e il promemoria esistenti invece di crearne di duplicati.
- **Aggiornamento in background + notifiche**: usa `BGAppRefreshTask` per controllare periodicamente nuovi compiti e inviare una notifica locale su iPhone.
- **Impostazioni personalizzabili**: scegli il Calendario e la Lista Promemoria di destinazione, l'orario predefinito per compiti senza ora specifica, la durata degli eventi e l'intervallo di giorni futuri.

## Come aprirla e installarla su iPhone
1. Apri [ClasseVivaSync.xcodeproj](ClasseVivaSync.xcodeproj) in **Xcode**.
2. Seleziona il target **ClasseVivaSync** > **Signing & Capabilities** e imposta il tuo **Team** (va benissimo anche un Apple ID gratuito *Personal Team*).
3. Collega l'iPhone al Mac (o scegli un simulatore iOS) e premi **Run (`⌘R`)**.
4. Al primo avvio, accedi con il tuo codice utente e password di ClasseViva e concedi i permessi a **Calendario**, **Promemoria** e **Notifiche**.

## Struttura del progetto
- `ClasseVivaSync/ClasseVivaSyncApp.swift`: entry point SwiftUI e gestione `BGAppRefreshTask`
- `ClasseVivaSync/Models/ClasseVivaModels.swift`: modelli `Codable` per Login e Agenda/Compiti
- `ClasseVivaSync/Services/ClasseVivaAPI.swift`: client REST per `web.spaggiari.eu/rest/v1`
- `ClasseVivaSync/Services/KeychainService.swift`: salvataggio sicuro credenziali nel Portachiavi iOS
- `ClasseVivaSync/Services/EventKitService.swift`: creazione/aggiornamento eventi e promemoria in `EKEventStore`
- `ClasseVivaSync/Services/SyncStore.swift`: salvataggio locale mappatura compiti e impostazioni
- `ClasseVivaSync/Services/SyncManager.swift`: coordinamento sincronizzazione e notifiche
- `ClasseVivaSync/Views/`: schermate `LoginView`, `HomeworkListView`, `SettingsView`, `ContentView`
