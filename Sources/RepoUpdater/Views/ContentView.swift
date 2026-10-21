import SwiftUI

struct ContentView: View {
    @Environment(AppStore.self) private var store
    @State private var showsAddSheet = false
    @State private var showsDiscoverySheet = false
    @State private var didRunInitialCheck = false
    @AppStorage(AppPreferenceKeys.showDockBadge) private var showDockBadge = true

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            List(selection: $store.selection) {
                Section("正在管理") {
                    ForEach(store.displayedApps) { app in
                        AppRow(app: app, activity: store.activity[app.id] ?? .idle)
                            .tag(app.id)
                            .contextMenu {
                                Button(
                                    app.isPinned ? "取消置顶" : "置顶",
                                    systemImage: app.isPinned ? "pin.slash" : "pin"
                                ) {
                                    store.togglePinned(app.id)
                                }
                                Divider()
                                Picker("更新来源", selection: Binding(
                                    get: { app.updateSource },
                                    set: { source in Task { await store.setUpdateSource(source, for: app.id) } }
                                )) {
                                    ForEach(UpdateSourcePreference.allCases, id: \.self) { source in
                                        Text(source.title).tag(source)
                                    }
                                }
                                .pickerStyle(.menu)
                                .disabled((store.activity[app.id] ?? .idle).isBusy)
                                Divider()
                                if (store.activity[app.id] ?? .idle).isCancellable {
                                    Button("取消更新", role: .destructive) {
                                        store.cancelUpdate(app.id)
                                    }
                                } else {
                                    Button("检查更新") { Task { await store.check(app.id) } }
                                        .disabled((store.activity[app.id] ?? .idle).isBusy)
                                    Divider()
                                    Button("移除") { store.remove(app.id) }
                                        .disabled((store.activity[app.id] ?? .idle).isBusy)
                                    Button("排除并停止管理", systemImage: "eye.slash", role: .destructive) {
                                        store.excludeFromDiscovery(app.id)
                                    }
                                    .disabled((store.activity[app.id] ?? .idle).isBusy)
                                }
                            }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 275, max: 330)
            .navigationTitle("RepoUpdater")
            .overlay {
                if store.apps.isEmpty { EmptySidebarView { showsAddSheet = true } }
            }
            .toolbar {
                ToolbarItemGroup {
                    Button { showsAddSheet = true } label: {
                        Label("添加应用", systemImage: "plus")
                    }
                    Button { showsDiscoverySheet = true } label: {
                        Label("扫描应用", systemImage: "sparkle.magnifyingglass")
                    }
                    Button { Task { await store.checkAll() } } label: {
                        Label("检查全部", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.apps.isEmpty)
                }
            }
        } detail: {
            if let app = store.selectedApp {
                AppDetailView(app: app, activity: store.activity[app.id] ?? .idle)
            } else {
                ContentUnavailableView(
                    "选择一个应用",
                    systemImage: "square.stack.3d.up",
                    description: Text("查看版本及 Sparkle / GitHub 更新状态")
                )
            }
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $showsAddSheet) { AddAppSheet() }
        .sheet(isPresented: $showsDiscoverySheet) { ApplicationDiscoverySheet() }
        .task {
            guard !didRunInitialCheck else { return }
            didRunInitialCheck = true
            await store.refreshAllOnLaunch()
        }
        .onAppear {
            ApplicationPresentationController.applyDockPresentation()
            updateDockBadge()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.synchronizeInstalledApplications()
        }
        .onChange(of: showsDiscoverySheet) { _, _ in
            DispatchQueue.main.async { updateDockBadge() }
        }
        .onChange(of: updateCount) { _, _ in updateDockBadge() }
        .onChange(of: showDockBadge) { _, _ in updateDockBadge() }
        .alert("RepoUpdater", isPresented: messageBinding) {
            Button("好") { store.globalMessage = nil }
        } message: {
            Text(store.globalMessage ?? "")
        }
    }

    private var messageBinding: Binding<Bool> {
        Binding(
            get: { store.globalMessage != nil },
            set: { if !$0 { store.globalMessage = nil } }
        )
    }

    private var updateCount: Int { store.apps.filter(\.hasUpdate).count }

    private func updateDockBadge() {
        ApplicationPresentationController.updateDockBadge(count: updateCount, enabled: showDockBadge)
    }
}

private struct AppRow: View {
    let app: TrackedApp
    let activity: AppStore.Activity

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(path: app.applicationPath, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).lineLimit(1)
                HStack(spacing: 6) {
                    UpdateSourceBadge(source: app.sourceLabel)
                    Text(app.sourceDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(app.sourceDescription)
                }
            }
            Spacer(minLength: 4)
            if app.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("已置顶")
            }
            if case .downloading(let progress) = activity {
                ProgressView(value: progress.fraction)
                    .progressViewStyle(.circular)
                    .controlSize(.regular)
                    .frame(width: 38, height: 38)
                    .accessibilityLabel("下载进度")
                    .accessibilityValue(progress.percentageText)
            } else if activity.isBusy, activity != .checking {
                ProgressView()
                    .controlSize(.regular)
                    .frame(width: 38, height: 38)
            } else if app.hasUpdate {
                Text("更新")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.blue, in: Capsule())
                    .accessibilityLabel("有可用更新")
            } else if app.updateAvailability == .unverifiedPrerelease {
                Text("测试版").font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .help("可手动下载测试版，但无法确认是否比本机版本更新")
            }
        }
        .padding(.vertical, 3)
    }
}

private struct EmptySidebarView: View {
    let addAction: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("还没有应用").font(.headline)
            Text("添加一个已安装的开源应用")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("添加应用", action: addAction)
                .appActionControl()
        }
        .padding()
    }
}
