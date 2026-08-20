import SwiftUI

struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
            Text("RepoUpdater").font(.title2.bold())
            Text("版本 \(version)").foregroundStyle(.secondary)
            Text("管理通过 GitHub Releases 分发的 macOS 开源应用")
                .foregroundStyle(.secondary)
            Divider().frame(width: 320)
            Label("自动安装 DMG/ZIP，或将 PKG/7Z 下载到指定位置", systemImage: "checkmark.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "开发版"
    }
}
