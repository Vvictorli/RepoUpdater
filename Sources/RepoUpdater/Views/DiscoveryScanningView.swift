import SwiftUI

struct DiscoveryScanningView: View {
    let progress: DiscoveryProgress?

    var body: some View {
        VStack(spacing: 16) {
            if let progress, progress.total > 0 {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.blue)
                Text("正在识别 Sparkle / GitHub 更新源").font(.headline)
                progressBar(progress)
                Text(progress.currentApplication.map { "正在检查：\($0)" } ?? "正在整理匹配结果…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Label("已找到 \(progress.matched) 个更新源", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.large)
                Text("正在读取已安装应用…").font(.headline)
                Text("完成本地扫描后将显示详细进度")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func progressBar(_ progress: DiscoveryProgress) -> some View {
        VStack(spacing: 7) {
            ProgressView(value: progress.fraction)
                .progressViewStyle(.linear)
                .tint(.blue)
                .accessibilityLabel("扫描进度")
                .accessibilityValue("百分之 \(progress.percentage)")
            HStack {
                Text("已处理 \(progress.completed) / \(progress.total)")
                Spacer()
                Text("\(progress.percentage)%")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .frame(width: 420)
    }
}
