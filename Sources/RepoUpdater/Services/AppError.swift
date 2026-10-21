import Foundation

enum AppError: LocalizedError {
    case invalidApplication
    case missingBundleIdentifier
    case invalidRepository
    case missingUpdateSource(String)
    case invalidResponse
    case rateLimited
    case releaseNotFound
    case compatibleAssetNotFound
    case githubStatus(Int)
    case downloadFailed
    case archiveInvalid
    case bundleIdentifierMismatch(expected: String, actual: String)
    case invalidCodeSignature
    case updateCancelled
    case installFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidApplication: "请选择有效的 macOS 应用（.app）。"
        case .missingBundleIdentifier: "该应用没有 Bundle Identifier，无法安全更新。"
        case .invalidRepository: "GitHub 仓库格式应为 owner/repo。"
        case .missingUpdateSource(let source): "该应用未配置\(source)，请改选其他更新来源。"
        case .invalidResponse: "GitHub 返回了无法识别的响应。"
        case .rateLimited: "GitHub API 请求次数已达上限，请稍后再试。"
        case .releaseNotFound: "仓库没有可用的 Release，或仓库不存在。"
        case .compatibleAssetNotFound: "最新 Release 中没有可用的 DMG、ZIP、PKG 或 7Z 安装包。"
        case .githubStatus(let code): "GitHub 请求失败（HTTP \(code)）。"
        case .downloadFailed: "更新文件下载失败。"
        case .archiveInvalid: "更新包中没有找到有效的 .app。"
        case .bundleIdentifierMismatch(let expected, let actual):
            "应用身份不一致：期望 \(expected)，实际为 \(actual)。"
        case .invalidCodeSignature: "新应用的代码签名无效或与当前应用不一致。"
        case .updateCancelled: "更新已取消。"
        case .installFailed(let reason): "安装失败：\(reason)"
        }
    }
}
