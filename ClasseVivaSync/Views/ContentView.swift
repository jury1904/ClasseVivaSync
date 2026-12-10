import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var syncManager: SyncManager

    var body: some View {
        Group {
            if syncManager.session == nil {
                LoginView()
            } else {
                TabView {
                    HomeworkListView()
                        .tabItem {
                            Label("Compiti", systemImage: "book.closed")
                        }

                    SettingsView()
                        .tabItem {
                            Label("Impostazioni", systemImage: "gearshape")
                        }
                }
                .tint(.red)
            }
        }
    }
}
