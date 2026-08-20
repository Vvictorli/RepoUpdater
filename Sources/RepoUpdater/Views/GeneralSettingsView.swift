import AppKit
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage(AppPreferenceKeys.refreshOnLaunch) private var refreshOnLaunch = true
    @AppStorage(AppPreferenceKeys.installArchitecture) private var architecture = InstallArchitecturePreference.automatic.rawValue
    @AppStorage(AppPreferenceKeys.appearance) private var appearance = AppearancePreference.automatic.rawValue
    @AppStorage(AppPreferenceKeys.showDockBadge) private var showDockBadge = true
    @AppStorage(AppPreferenceKeys.downloadDirectory) private var downloadDirectory = ""
    @State private var launchAtLogin = false
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("应用") {
                Toggle("登录时启动", isOn: $launchAtLogin)
                Picker("外观", selection: $appearance) {
                    ForEach(AppearancePreference.allCases) { option in
                        Text(option.label).tag(option.rawValue)
                    }
                }
                Toggle("在程序坞图标显示更新数量", isOn: $showDockBadge)
            }
            Section("更新检查") {
                Toggle("启动时自动检查所有已管理应用", isOn: $refreshOnLaunch)
                LabeledContent("正在管理", value: "\(store.apps.count) 个应用")
            }
            Section("安装包") {
                Picker("首选架构", selection: $architecture) {
                    ForEach(InstallArchitecturePreference.allCases) { preference in
                        Text(preference.label).tag(preference.rawValue)
                    }
                }
                Text("Release 中的 DMG、ZIP、PKG 和 7Z 会全部列出；架构只决定推荐顺序。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("下载") {
                LabeledContent("保存位置") {
                    HStack(spacing: 10) {
                        Text(downloadDirectoryURL.path)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("选择…", action: chooseDownloadDirectory)
                    }
                }
                Text("PKG 和 7Z 仅下载到此文件夹，不会自动运行或解压。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .onAppear {
            refreshLoginStatus()
            ApplicationPresentationController.applyAppearance(appearance)
        }
        .onChange(of: launchAtLogin) { oldValue, newValue in
            guard oldValue != newValue else { return }
            updateLaunchAtLogin(newValue)
        }
        .onChange(of: appearance) { _, value in
            ApplicationPresentationController.applyAppearance(value)
        }
        .alert("无法更改登录项", isPresented: loginErrorBinding) {
            Button("好") { loginError = nil }
        } message: {
            Text(loginError ?? "")
        }
    }

    private var loginErrorBinding: Binding<Bool> {
        Binding(get: { loginError != nil }, set: { if !$0 { loginError = nil } })
    }

    private var downloadDirectoryURL: URL {
        downloadDirectory.isEmpty
            ? AppPreferences.defaultDownloadDirectoryURL
            : URL(fileURLWithPath: downloadDirectory, isDirectory: true)
    }

    private func chooseDownloadDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = downloadDirectoryURL
        panel.prompt = "选择"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        downloadDirectory = url.path
    }

    private func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLoginStatus()
            if enabled, SMAppService.mainApp.status == .requiresApproval {
                loginError = "请在“系统设置 → 通用 → 登录项与扩展”中允许 RepoUpdater。"
            }
        } catch {
            refreshLoginStatus()
            loginError = error.localizedDescription
        }
    }
}
