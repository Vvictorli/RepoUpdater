import AppKit
import SwiftUI

struct AddAppSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var applicationURL: URL?
    @State private var repository = ""
    @State private var errorMessage: String?
    @State private var isAdding = false
    @FocusState private var repositoryIsFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 16) {
                applicationSection
                repositorySection
                if let errorMessage { errorBanner(errorMessage) }
            }
            .padding(24)
            footer
        }
        .frame(width: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: repository) { _, _ in errorMessage = nil }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "square.and.arrow.down.on.square.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .blue.opacity(0.2), radius: 6, y: 2)
            VStack(alignment: .leading, spacing: 3) {
                Text("添加开源应用")
                    .font(.title2.weight(.semibold))
                Text("连接已安装的 App 与它的 GitHub Releases")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .background(.blue.opacity(0.055))
        .overlay(alignment: .bottom) { Divider() }
    }

    private var applicationSection: some View {
        FormCard(step: 1, title: "选择应用", subtitle: "选择需要由 RepoUpdater 管理的已安装应用") {
            HStack(spacing: 12) {
                if let applicationURL {
                    AppIcon(path: applicationURL.path, size: 40)
                } else {
                    Image(systemName: "app.badge")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.blue)
                        .frame(width: 40, height: 40)
                        .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(applicationName)
                        .font(.body.weight(.medium))
                    Text(applicationDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 12)
                Button(applicationURL == nil ? "选择应用…" : "更换…", action: chooseApplication)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            .padding(12)
            .frame(minHeight: 64)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(.quaternary) }
        }
    }

    private var applicationName: String {
        applicationURL?.deletingPathExtension().lastPathComponent ?? "尚未选择应用"
    }

    private var applicationDescription: String {
        applicationURL?.path ?? "从“应用程序”文件夹中选择一个 .app"
    }

    private var repositorySection: some View {
        FormCard(step: 2, title: "连接仓库", subtitle: "检查最新正式 Release 中支持的发布文件") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) {
                    Image(systemName: "link")
                        .foregroundStyle(repositoryIsFocused ? .blue : .secondary)
                    TextField("owner/repository 或 GitHub URL", text: $repository)
                        .textFieldStyle(.plain)
                        .focused($repositoryIsFocused)
                        .onSubmit { if canAdd { Task { await addApplication() } } }
                    if parsedRepository != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .accessibilityLabel("仓库格式有效")
                    }
                }
                .padding(.horizontal, 11)
                .frame(height: 38)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(
                            repositoryIsFocused ? Color.accentColor : Color(nsColor: .separatorColor),
                            lineWidth: repositoryIsFocused ? 2 : 1
                        )
                }
                if let parsedRepository {
                    Label("将检查 \(parsedRepository.slug) 的 Releases", systemImage: "checkmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("可粘贴 owner/repo 或完整的 github.com 地址")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("取消", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .appActionControl()
            Spacer()
            Button(action: { Task { await addApplication() } }) {
                HStack(spacing: 7) {
                    if isAdding { ProgressView().controlSize(.small) }
                    Text(isAdding ? "正在添加…" : "添加应用")
                }
                .frame(minWidth: 82)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .appActionControl()
            .disabled(!canAdd)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var parsedRepository: GitHubRepository? { GitHubRepository(input: repository) }
    private var canAdd: Bool { applicationURL != nil && parsedRepository != nil && !isAdding }

    private func errorBanner(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).stroke(.red.opacity(0.18)) }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK { applicationURL = panel.url }
    }

    private func addApplication() async {
        guard let applicationURL else { return }
        isAdding = true
        defer { isAdding = false }
        do {
            try await store.add(applicationURL: applicationURL, repositoryInput: repository)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct FormCard<Content: View>: View {
    let step: Int
    let title: String
    let subtitle: String
    private let content: Content

    init(step: Int, title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.step = step
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(step)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.blue)
                .frame(width: 24, height: 24)
                .background(.blue.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                content
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 13))
    }
}
