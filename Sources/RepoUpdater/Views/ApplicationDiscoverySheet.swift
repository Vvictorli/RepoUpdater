import SwiftUI

struct ApplicationDiscoverySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var applications: [DiscoveredApplication] = []
    @State private var isScanning = true
    @State private var isAdding = false
    @State private var statusText = "正在读取应用信息…"
    @State private var errorMessage: String?
    @State private var searchingIdentifiers = Set<String>()
    @State private var usesGitHubToken = GitHubTokenStore.hasToken
    @State private var scanProgress: DiscoveryProgress?
    @State private var manualApplication: DiscoveredApplication?
    @State private var confirmsBatchExclusion = false

    private let discoveryService = ApplicationDiscoveryService()
    private let exclusionRepository = DiscoveryExclusionRepository()

    var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: 720, height: 590)
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await scan() }
        .sheet(item: $manualApplication) { application in
            ManualRepositorySheet(application: application) { repository in
                Task { await assign(repository, to: application.bundleIdentifier) }
            }
        }
        .confirmationDialog(
            "排除所选的 \(selectedForExclusionCount) 个应用？",
            isPresented: $confirmsBatchExclusion
        ) {
            Button("排除所选", role: .destructive, action: excludeSelected)
            Button("取消", role: .cancel) {}
        } message: {
            Text("这些应用下次扫描时不会出现，可在设置的“排除项”中恢复。")
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text("发现开源应用").font(.title2.weight(.semibold))
                Text("扫描已安装应用，并匹配带有 DMG、ZIP、PKG 或 7Z 的 GitHub Release")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !isScanning {
                Button { Task { await scan() } } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
                .appActionControl()
                .disabled(isAdding)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .background(.blue.opacity(0.055))
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var content: some View {
        if isScanning {
            DiscoveryScanningView(progress: scanProgress)
        } else if applications.isEmpty {
            ContentUnavailableView(
                "没有发现可添加的应用",
                systemImage: "checkmark.circle",
                description: Text("已管理和来自 Mac App Store 的应用不会重复显示")
            )
        } else {
            VStack(spacing: 0) {
                summaryBar
                List {
                    ForEach($applications) { $application in
                        DiscoveryRow(
                            application: $application,
                            isSearching: searchingIdentifiers.contains(application.bundleIdentifier),
                            findAction: { Task { await findRepository(for: application.bundleIdentifier) } },
                            manualAction: { manualApplication = application },
                            excludeAction: { exclude(application) }
                        )
                    }
                }
                .listStyle(.inset)
                if let errorMessage { errorBanner(errorMessage) }
            }
        }
    }

    private var summaryBar: some View {
        HStack {
            Text("找到 \(applications.count) 个应用")
            Text("·").foregroundStyle(.tertiary)
            Text("\(matchedCount) 个仓库候选")
                .foregroundStyle(.secondary)
            Spacer()
            Button("排除所选（\(selectedForExclusionCount)）", role: .destructive) {
                confirmsBatchExclusion = true
            }
                .disabled(selectedForExclusionCount == 0)
            Button("选择高度可信") {
                for index in applications.indices {
                    applications[index].isSelected = applications[index].match?.confidence == .high
                        && applications[index].match?.hasCompatibleRelease == true
                }
            }
            .buttonStyle(.link)
        }
        .font(.callout)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var footer: some View {
        HStack {
            Text("名称匹配可能不准确，添加前请确认仓库。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(searchPolicyDescription)
            Spacer()
            Button("取消", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .appActionControl()
            Button(action: { Task { await addSelected() } }) {
                HStack(spacing: 7) {
                    if isAdding { ProgressView().controlSize(.small) }
                    Text(isAdding ? statusText : "添加所选（\(selectedCount)）")
                }
                .frame(minWidth: 112)
            }
            .buttonStyle(.borderedProminent)
            .appActionControl()
            .disabled(selectedCount == 0 || isAdding || isScanning)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .top) { Divider() }
    }

    private var matchedCount: Int { applications.filter { $0.match != nil }.count }
    private var selectedCount: Int { applications.filter { $0.isSelected && $0.match != nil }.count }
    private var selectedForExclusionCount: Int { applications.filter(\.isSelected).count }
    private var searchPolicyDescription: String {
        usesGitHubToken
            ? "已使用 GitHub Token：自动搜索全部应用，仍受 GitHub 官方限流约束。"
            : "未配置 GitHub Token：每次自动搜索前 10 个应用，可在设置中解除此限制。"
    }

    private func scan() async {
        isScanning = true
        errorMessage = nil
        scanProgress = nil
        usesGitHubToken = GitHubTokenStore.hasToken
        statusText = usesGitHubToken ? "正在扫描并搜索全部应用…" : "正在扫描 Applications…"
        let ignored = (try? exclusionRepository.load().map(\.bundleIdentifier)) ?? []
        let excluded = Set(store.apps.map(\.bundleIdentifier)).union(ignored)
        applications = await discoveryService.discover(excluding: excluded) { progress in
            scanProgress = progress
        }
        isScanning = false
    }

    private func addSelected() async {
        let selected = applications.filter { $0.isSelected && $0.match != nil }
        guard !selected.isEmpty else { return }
        isAdding = true
        defer { isAdding = false }
        var failures: [String] = []
        for (offset, application) in selected.enumerated() {
            guard let repository = application.match?.repository else { continue }
            statusText = "正在添加 \(offset + 1)/\(selected.count)"
            do {
                try await store.add(
                    applicationURL: application.applicationURL,
                    repositoryInput: repository.slug
                )
            } catch {
                failures.append("\(application.name)：\(error.localizedDescription)")
            }
        }
        if failures.isEmpty { dismiss() } else { errorMessage = failures.joined(separator: "\n") }
    }

    private func findRepository(for identifier: String) async {
        guard let index = applications.firstIndex(where: { $0.bundleIdentifier == identifier }) else { return }
        searchingIdentifiers.insert(identifier)
        defer { searchingIdentifiers.remove(identifier) }
        let match = await discoveryService.findMatch(for: applications[index])
        guard let currentIndex = applications.firstIndex(where: { $0.bundleIdentifier == identifier }) else { return }
        applications[currentIndex].match = match
        applications[currentIndex].isSelected = match?.confidence == .high && match?.hasCompatibleRelease == true
    }

    private func assign(_ repository: GitHubRepository, to identifier: String) async {
        guard let index = applications.firstIndex(where: { $0.bundleIdentifier == identifier }) else { return }
        searchingIdentifiers.insert(identifier)
        defer { searchingIdentifiers.remove(identifier) }
        let match = await discoveryService.match(repository, for: applications[index])
        guard let currentIndex = applications.firstIndex(where: { $0.bundleIdentifier == identifier }) else { return }
        applications[currentIndex].applyManualMatch(match)
    }

    private func exclude(_ application: DiscoveredApplication) {
        do {
            try exclusionRepository.add(application)
            withAnimation { applications.removeAll { $0.id == application.id } }
        } catch {
            errorMessage = "无法保存排除项：\(error.localizedDescription)"
        }
    }

    private func excludeSelected() {
        let selected = applications.filter(\.isSelected)
        guard !selected.isEmpty else { return }
        do {
            try exclusionRepository.add(selected)
            let identifiers = Set(selected.map(\.bundleIdentifier))
            withAnimation { applications.removeAll { identifiers.contains($0.bundleIdentifier) } }
        } catch {
            errorMessage = "无法保存排除项：\(error.localizedDescription)"
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.red.opacity(0.08))
    }
}
