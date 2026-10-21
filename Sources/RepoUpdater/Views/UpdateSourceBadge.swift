import SwiftUI

struct UpdateSourceBadge: View {
    let source: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(source)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(colorScheme == .dark ? Color.black.opacity(0.9) : .white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
            .fixedSize()
            .accessibilityLabel("更新来源：\(source)")
    }

    private var background: Color {
        if source == "Sparkle" {
            return colorScheme == .dark
                ? Color(red: 0.34, green: 0.82, blue: 0.72)
                : Color(red: 0.0, green: 0.40, blue: 0.37)
        }
        return colorScheme == .dark
            ? Color(red: 0.75, green: 0.62, blue: 1.0)
            : Color(red: 0.40, green: 0.23, blue: 0.70)
    }
}

struct UpdateAvailabilityLabel: View {
    let availability: UpdateAvailability

    var body: some View {
        switch availability {
        case .unknown:
            Label("尚未检查或无法比较版本", systemImage: "questionmark.circle").foregroundStyle(.secondary)
        case .current:
            Label("版本相同，暂无更新", systemImage: "checkmark.circle").foregroundStyle(.green)
        case .updateAvailable:
            Label("发现新版本", systemImage: "arrow.up.circle").foregroundStyle(.blue)
        case .installedNewer:
            Label("已安装版本高于更新源版本", systemImage: "info.circle").foregroundStyle(.secondary)
        case .unverifiedPrerelease:
            Label("检测到测试版，当前版本无法精确比较", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
        }
    }
}
