import SwiftUI

struct ExclusionsSettingsView: View {
    @State private var exclusions: [ExcludedApplication] = []
    @State private var errorMessage: String?
    @State private var installationIndex = ExclusionInstallationIndex(isComplete: false)
    @State private var showsMissing = false
    @State private var isLoading = false
    @State private var confirmsCleanup = false
    private let repository = DiscoveryExclusionRepository()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("显示未找到（\(missingCount)）", isOn: $showsMissing)
                Spacer()
                Button("刷新", systemImage: "arrow.clockwise") { Task { await reload() } }
                    .disabled(isLoading)
                Button("清理未找到", systemImage: "trash") { confirmsCleanup = true }
                    .disabled(isLoading || missingCount == 0)
            }.padding(16)
            Text("核对 /Applications 和 ~/Applications；未找到的记录默认隐藏，仍保留排除偏好。")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.bottom, 8)
            Divider()
            if isLoading {
                ProgressView("正在核对本地应用…").controlSize(.small).padding(8)
            } else if !installationIndex.isComplete {
                Text("部分目录或应用信息无法读取，未确认的记录暂不隐藏或清理。")
                    .font(.caption).foregroundStyle(.secondary).padding(8)
            }
            if exclusions.isEmpty {
                ContentUnavailableView(
                    "没有排除项",
                    systemImage: "eye.slash",
                    description: Text("在发现页面排除的应用会显示在这里")
                )
            } else {
                List(visibleExclusions) { application in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(application.name).font(.body.weight(.medium))
                            Text(application.bundleIdentifier)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            if installationIndex.isMissing(application.bundleIdentifier) {
                                Text("扫描目录中未找到").font(.caption).foregroundStyle(.secondary)
                            } else if !installationIndex.installedIdentifiers.contains(application.bundleIdentifier) {
                                Text("安装状态未确认").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("恢复扫描") { restore(application) }
                    }
                    .padding(.vertical, 5)
                    .listRowBackground(Color.clear)
                }
                .scrollContentBackground(.hidden)
                .overlay {
                    if visibleExclusions.isEmpty {
                        ContentUnavailableView("没有仍在扫描目录中的排除项", systemImage: "checkmark.circle",
                            description: Text("可打开“显示未找到”查看保留的记录"))
                    }
                }
                HStack {
                    Text("显示 \(visibleExclusions.count) / \(exclusions.count) 项")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("全部恢复", role: .destructive, action: restoreAll)
                        .appActionControl()
                }
                .padding(16)
                .background(Color(nsColor: .windowBackgroundColor))
                .overlay(alignment: .top) { Divider() }
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red).padding(8)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await reload() }
        }
        .confirmationDialog("清理未找到的排除记录？", isPresented: $confirmsCleanup) {
            Button("清理记录", role: .destructive) { Task { await cleanup() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅清理扫描目录中未找到的记录，不删除应用文件。若应用在其他位置，或以后重新安装，将不再自动排除。")
        }
    }

    private var missingCount: Int { exclusions.filter { installationIndex.isMissing($0.bundleIdentifier) }.count }
    private var visibleExclusions: [ExcludedApplication] {
        exclusions.filter { showsMissing || !installationIndex.isMissing($0.bundleIdentifier) }
    }

    private func reload() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        installationIndex = await Task.detached { ExclusionInstallationIndex.scan() }.value
        do { exclusions = try repository.load(); errorMessage = nil }
        catch { errorMessage = error.localizedDescription }
    }

    private func cleanup() async {
        guard !isLoading else { return }
        await reload()
        do {
            try repository.removeMissing(using: installationIndex)
            exclusions = try repository.load()
        } catch { errorMessage = error.localizedDescription }
    }

    private func restore(_ application: ExcludedApplication) {
        do {
            try repository.remove(application.bundleIdentifier)
            exclusions.removeAll { $0.id == application.id }
        } catch { errorMessage = error.localizedDescription }
    }

    private func restoreAll() {
        do {
            try repository.removeAll()
            exclusions = []
        } catch { errorMessage = error.localizedDescription }
    }
}
