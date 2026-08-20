import SwiftUI

@main
struct RepoUpdaterApp: App {
    @NSApplicationDelegateAdaptor(RepoUpdaterApplicationDelegate.self) private var applicationDelegate
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environment(store)
                .frame(minWidth: 900, minHeight: 680)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1000, height: 800)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("检查所有更新") {
                    Task { await store.checkAll() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environment(store)
        }
    }
}
