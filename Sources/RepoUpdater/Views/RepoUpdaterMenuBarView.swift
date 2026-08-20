import AppKit
import SwiftUI

struct RepoUpdaterMenuBarView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("打开 RepoUpdater") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("检查所有更新") {
            Task { await store.checkAll() }
        }
        .disabled(store.apps.isEmpty)
        Divider()
        SettingsLink { Text("设置…") }
        Divider()
        Button("退出 RepoUpdater") { NSApp.terminate(nil) }
    }
}
