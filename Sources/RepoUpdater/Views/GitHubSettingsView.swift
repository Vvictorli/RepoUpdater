import SwiftUI

struct GitHubSettingsView: View {
    @State private var tokenInput = ""
    @State private var hasSavedToken = GitHubTokenStore.hasToken
    @State private var isSaving = false
    @State private var feedback: GitHubFeedback?
    @FocusState private var tokenFieldFocused: Bool

    private let authenticationService = GitHubAuthenticationService()

    var body: some View {
        Form {
            statusSection
            tokenSection
            helpSection
        }
        .formStyle(.grouped)
        .padding(12)
        .onAppear {
            tokenFieldFocused = false
            DispatchQueue.main.async { tokenFieldFocused = false }
        }
    }

    private var statusSection: some View {
        Section("GitHub 访问") {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasSavedToken ? "已安全保存 Access Token" : "尚未配置 Access Token")
                    Text(hasSavedToken ? "自动发现将搜索全部应用" : "自动发现每次最多搜索 10 个应用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: hasSavedToken ? "checkmark.shield.fill" : "key.fill")
                    .foregroundStyle(hasSavedToken ? .green : .secondary)
            }
        }
    }

    private var tokenSection: some View {
        Section("Access Token") {
            HStack(alignment: .center, spacing: 16) {
                Text("Access Token")
                    .frame(width: 86, alignment: .leading)
                SecureField("", text: $tokenInput)
                    .textFieldStyle(.roundedBorder)
                    .focused($tokenFieldFocused)
                    .frame(maxWidth: .infinity)
            }
            .frame(minHeight: 40, alignment: .center)
            HStack {
                if hasSavedToken { Button("移除 Token", role: .destructive, action: removeToken) }
                Spacer()
                Button(action: saveToken) {
                    HStack(spacing: 6) {
                        if isSaving { ProgressView().controlSize(.small) }
                        Text(isSaving ? "正在验证…" : "验证并保存")
                    }
                }
                .buttonStyle(.borderedProminent)
                .appActionControl()
                .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
            }
            if let feedback {
                Label(feedback.message, systemImage: feedback.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(feedback.isSuccess ? .green : .red)
            }
        }
    }

    private var helpSection: some View {
        Section("说明") {
            Text("Token 仅用于提高公开 GitHub API 请求额度，并保存在当前 Mac 的系统 Keychain 中。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Link(destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!) {
                Label("申请 GitHub Access Token", systemImage: "arrow.up.right.square")
            }
        }
    }

    private func saveToken() {
        let value = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        isSaving = true
        feedback = nil
        Task {
            do {
                let account = try await authenticationService.accountName(for: value)
                try GitHubTokenStore.save(value)
                hasSavedToken = true
                tokenInput = ""
                feedback = GitHubFeedback(message: "已连接 GitHub 账号 @\(account)。", isSuccess: true)
            } catch {
                feedback = GitHubFeedback(message: error.localizedDescription, isSuccess: false)
            }
            isSaving = false
        }
    }

    private func removeToken() {
        do {
            try GitHubTokenStore.delete()
            hasSavedToken = false
            tokenInput = ""
            feedback = GitHubFeedback(message: "Token 已从 Keychain 移除。", isSuccess: true)
        } catch {
            feedback = GitHubFeedback(message: error.localizedDescription, isSuccess: false)
        }
    }
}

private struct GitHubFeedback {
    let message: String
    let isSuccess: Bool
}
