import AppKit
import SwiftUI
import Testing
@testable import RepoUpdater

struct SourceBadgePreviewTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REPOUPDATER_BADGE_PREVIEW"] == "1"))
    @MainActor func rendersLightAndDarkSourceBadges() throws {
        let preview = HStack(spacing: 0) {
            panel(.light)
            panel(.dark)
        }
        let renderer = ImageRenderer(content: preview)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build/source-badges-preview.png"))
    }

    private func panel(_ scheme: ColorScheme) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(scheme == .dark ? "深色模式" : "浅色模式").font(.headline)
            row("Termora", source: "GitHub", detail: "TermoraDev/termora")
            row("KeyboardHolder", source: "Sparkle", detail: "应用内置更新源")
        }
        .padding(24)
        .frame(width: 320, alignment: .leading)
        .foregroundStyle(scheme == .dark ? Color.white : Color.black)
        .background(scheme == .dark ? Color(white: 0.14) : Color(white: 0.93))
        .environment(\.colorScheme, scheme)
    }

    private func row(_ name: String, source: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.body)
            HStack(spacing: 6) {
                UpdateSourceBadge(source: source)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
