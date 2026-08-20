import SwiftUI

struct ManualRepositorySheet: View {
    let application: DiscoveredApplication
    let confirm: (GitHubRepository) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var repositoryInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                AppIcon(path: application.applicationURL.path, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("手动指定 GitHub 仓库").font(.title2.bold())
                    Text(application.name).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("GitHub 仓库").font(.headline)
                TextField("owner/repository 或完整 GitHub URL", text: $repositoryInput)
                    .textFieldStyle(.roundedBorder)
                Text("保存后会检查最新 Release 中的 DMG、ZIP、PKG 或 7Z，并自动选中此应用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("取消", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .appActionControl()
                Button("确认") {
                    guard let repository else { return }
                    confirm(repository)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .appActionControl()
                .disabled(repository == nil)
            }
        }
        .padding(24)
        .frame(width: 500)
    }

    private var repository: GitHubRepository? {
        GitHubRepository(input: repositoryInput)
    }
}
