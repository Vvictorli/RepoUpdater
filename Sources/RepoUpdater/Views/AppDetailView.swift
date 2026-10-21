import SwiftUI

struct AppDetailView: View {
    @Environment(AppStore.self) private var store
    let app: TrackedApp
    let activity: AppStore.Activity
    @State private var selectedAssetName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                versionCard
                if app.canDownloadRelease, let release = app.availableRelease {
                    assetCard(release)
                }
                sourceCard
                if case .failed(let message) = activity { errorCard(message) }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(36)
        }
        .navigationTitle(app.name)
        .toolbar { ToolbarItem { checkButton } }
    }

    private var header: some View {
        HStack(spacing: 18) {
            AppIcon(path: app.applicationPath, size: 72)
            VStack(alignment: .leading, spacing: 5) {
                Text(app.name).font(.largeTitle.bold())
                Text(app.bundleIdentifier)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var versionCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    VersionColumn(title: "已安装", version: app.installedVersion)
                        .frame(maxWidth: .infinity)
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.tertiary)
                        .frame(width: 44)
                    VersionColumn(
                        title: app.availableRelease?.isPrerelease == true ? "测试版" : "更新源版本",
                        version: app.availableRelease?.displayVersion ?? "—"
                    )
                    .frame(maxWidth: .infinity)
                }
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        statusLabel
                        Spacer()
                    }
                    if case .downloading(let progress) = activity {
                        downloadProgress(progress)
                    }
                }
            }
            .padding(8)
        } label: {
            Label("版本", systemImage: "shippingbox")
        }
    }

    private func assetCard(_ release: ReleaseInfo) -> some View {
        let currentAsset = selectedAsset(in: release)
        return GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                Picker("", selection: $selectedAssetName) {
                    ForEach(release.assets, id: \.name) { asset in
                        HStack(alignment: .center, spacing: 10) {
                            Text(asset.name)
                            Spacer()
                            Text(asset.formattedSize).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 2)
                        .tag(asset.name)
                    }
                }
                .labelsHidden()
                .pickerStyle(.radioGroup)

                Divider()
                HStack {
                    Text(assetHelpText(currentAsset))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if activity.isCancellable {
                        Button("取消", role: .cancel) { store.cancelUpdate(app.id) }
                            .appActionControl()
                    }
                    Button(downloadButtonTitle(for: currentAsset)) {
                        guard let asset = selectedAsset(in: release) else { return }
                        store.startUpdate(app.id, asset: asset)
                    }
                    .buttonStyle(.borderedProminent)
                    .appActionControl()
                    .disabled(activity.isBusy || selectedAsset(in: release) == nil)
                }
            }
            .padding(8)
        } label: {
            Label("选择发布文件", systemImage: "externaldrive")
        }
        .onAppear { selectRecommendedAsset(in: release) }
        .onChange(of: release) { _, _ in selectRecommendedAsset(in: release) }
    }

    private func selectedAsset(in release: ReleaseInfo) -> ReleaseAsset? {
        release.assets.first { $0.name == selectedAssetName }
    }

    private func selectRecommendedAsset(in release: ReleaseInfo) {
        guard selectedAsset(in: release) == nil else { return }
        selectedAssetName = release.recommendedAsset?.name ?? ""
    }

    private var sourceCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("更新方式") { UpdateSourceBadge(source: app.sourceLabel) }
                if app.usesSparkle, let feed = app.sparkleFeedURL {
                    LabeledContent("Sparkle 更新源") {
                        Link(feed.host ?? feed.absoluteString, destination: feed)
                            .help(feed.absoluteString)
                    }
                } else if let repository = app.repository {
                    LabeledContent("GitHub 仓库", value: repository.slug)
                }
                LabeledContent("安装位置", value: app.applicationPath)
                LabeledContent("上次检查", value: lastCheckedText)
                if let release = app.availableRelease {
                    Divider()
                    Link(destination: release.pageURL) {
                        Label(app.usesSparkle ? "打开更新说明 / 更新源" : "打开 Release 页面", systemImage: "arrow.up.right.square")
                    }
                }
            }
            .padding(8)
        } label: {
            Label("来源", systemImage: "link")
        }
    }

    private var checkButton: some View {
        Button { Task { await store.check(app.id) } } label: {
            Label("检查更新", systemImage: "arrow.clockwise")
        }
        .disabled(activity.isBusy)
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch activity {
        case .checking: Label("正在检查更新源…", systemImage: "network")
        case .downloading(let progress):
            Label("正在下载 \(progress.percentageText)", systemImage: "arrow.down.circle")
        case .verifying: Label("正在验证安装包…", systemImage: "checkmark.shield")
        case .installing: Label("正在验证并安装…", systemImage: "checkmark.shield")
        case .cancelling: Label("正在取消并清理临时文件…", systemImage: "xmark.circle")
        case .failed: Label("操作失败", systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        case .idle: UpdateAvailabilityLabel(availability: app.updateAvailability)
        }
    }

    private func downloadProgress(_ progress: DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ProgressView(value: progress.fraction)
                .progressViewStyle(.linear)
                .accessibilityLabel("下载进度")
                .accessibilityValue(progress.percentageText)
            HStack {
                Text(progress.transferredText)
                Spacer()
                Text(progress.percentageText)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private func downloadButtonTitle(for asset: ReleaseAsset?) -> String {
        switch activity {
        case .downloading(let progress): return "下载中 \(progress.percentageText)"
        case .verifying: return "正在验证…"
        case .installing: return "正在安装…"
        case .cancelling: return "正在取消…"
        default: return asset?.isDownloadOnly == true || app.requiresManualDownload ? "下载到本地" : "下载并安装"
        }
    }

    private func assetHelpText(_ asset: ReleaseAsset?) -> String {
        if app.updateAvailability == .unverifiedPrerelease {
            return "本机未记录测试版编号。仅下载到设置目录，请确认版本后自行安装；不会自动降级。"
        }
        if app.usesSparkle {
            return "下载到设置的保存位置；请通过原应用更新或手动安装，本工具不代替 Sparkle 的签名安装验证。"
        }
        if asset?.isDownloadOnly == true {
            return "PKG 和 7Z 只会下载到设置的保存位置，不会自动运行。"
        }
        return "将验证 Bundle ID 和开发者代码签名后再替换应用。"
    }

    private func errorCard(_ message: String) -> some View {
        GroupBox {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                Text(message).textSelection(.enabled)
                Spacer()
                Button("重试") { Task { await store.check(app.id) } }
                    .appActionControl()
            }
            .padding(8)
        }
    }

    private var lastCheckedText: String {
        app.lastCheckedAt?.formatted(date: .abbreviated, time: .shortened) ?? "尚未检查"
    }
}

private struct VersionColumn: View {
    let title: String
    let version: String

    var body: some View {
        VStack(alignment: .center, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(version).font(.title2.monospacedDigit().weight(.semibold))
        }
    }
}
