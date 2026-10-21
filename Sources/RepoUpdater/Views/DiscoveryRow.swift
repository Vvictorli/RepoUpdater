import SwiftUI

struct DiscoveryRow: View {
    @Binding var application: DiscoveredApplication
    let isSearching: Bool
    let findAction: () -> Void
    let manualAction: () -> Void
    let excludeAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: $application.isSelected)
                .labelsHidden()
            AppIcon(path: application.applicationURL.path, size: 36)
            identity
            Spacer()
            if let feed = application.sparkleFeedURL {
                VStack(alignment: .trailing, spacing: 4) {
                    Link(feed.host ?? "更新源", destination: feed).lineLimit(1)
                    HStack(spacing: 6) {
                        UpdateSourceBadge(source: "Sparkle")
                        Text("应用内置源").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .help(feed.absoluteString)
            } else if let match = application.match { repositoryMatch(match) } else { unmatchedActions }
            optionsMenu
        }
        .padding(.vertical, 7)
        .contextMenu {
            Button("手动指定 GitHub 仓库", action: manualAction)
            Button("以后扫描时排除", role: .destructive, action: excludeAction)
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(application.name).font(.body.weight(.medium))
            Text("\(application.bundleIdentifier) · \(application.version)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func repositoryMatch(_ match: RepositoryMatch) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            Link(destination: match.repository.webURL) {
                HStack(spacing: 4) {
                    Text(match.repository.slug)
                    Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold))
                }
                .font(.callout.monospaced())
            }
            .help("在 GitHub 打开 \(match.repository.slug)")
            HStack(spacing: 6) {
                UpdateSourceBadge(source: "GitHub")
                archiveStatus(match)
                ConfidenceBadge(confidence: match.confidence)
            }
        }
    }

    @ViewBuilder
    private func archiveStatus(_ match: RepositoryMatch) -> some View {
        if match.hasCompatibleRelease {
            Label("DMG / ZIP / PKG / 7Z", systemImage: "checkmark.circle.fill")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.green)
        } else {
            Text("安装包未验证").font(.caption2).foregroundStyle(.orange)
        }
    }

    private var unmatchedActions: some View {
        HStack(spacing: 7) {
            Text("未找到可靠仓库").font(.caption).foregroundStyle(.tertiary)
            Button(action: findAction) {
                if isSearching { ProgressView().controlSize(.small) } else { Text("查找") }
            }
            .appActionControl()
            .disabled(isSearching)
        }
    }

    private var optionsMenu: some View {
        Menu {
            Button("手动指定 GitHub 仓库", systemImage: "link.badge.plus", action: manualAction)
            Divider()
            Button("以后扫描时排除", systemImage: "eye.slash", role: .destructive, action: excludeAction)
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                .frame(width: 28, height: 28)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("更多操作")
    }
}

private struct ConfidenceBadge: View {
    let confidence: RepositoryMatch.Confidence

    var body: some View {
        Text(confidence.label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(foreground.opacity(0.11), in: Capsule())
    }

    private var foreground: Color {
        switch confidence {
        case .high: .green
        case .medium: .orange
        case .low: .secondary
        }
    }
}
