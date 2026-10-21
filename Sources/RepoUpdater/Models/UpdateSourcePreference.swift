import Foundation

enum UpdateSourcePreference: String, Codable, CaseIterable, Sendable {
    case automatic, github, sparkle

    var title: String {
        switch self {
        case .automatic: "自动（GitHub 优先）"
        case .github: "仅 GitHub"
        case .sparkle: "仅 Sparkle"
        }
    }
}
