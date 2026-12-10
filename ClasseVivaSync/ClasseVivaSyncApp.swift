import BackgroundTasks
import SwiftUI

@main
struct ClasseVivaSyncApp: App {
    @StateObject private var syncManager = SyncManager.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(syncManager)
        }
        .backgroundTask(.appRefresh(SyncManager.backgroundTaskIdentifier)) {
            await syncManager.syncNow(sendNotificationsForNew: true)
            await syncManager.scheduleBackgroundRefresh()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active, syncManager.session != nil {
                Task {
                    await syncManager.syncNow(sendNotificationsForNew: false)
                }
            } else if newPhase == .background, syncManager.session != nil {
                syncManager.scheduleBackgroundRefresh()
            }
        }
    }
}
