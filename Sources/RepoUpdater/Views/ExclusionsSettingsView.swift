import SwiftUI

struct ExclusionsSettingsView: View {
    @State private var exclusions: [ExcludedApplication] = []
    @State private var errorMessage: String?
    private let repository = DiscoveryExclusionRepository()

    var body: some View {
        VStack(spacing: 0) {
            if exclusions.isEmpty {
                ContentUnavailableView(
                    "没有排除项",
                    systemImage: "eye.slash",
                    description: Text("在发现页面排除的应用会显示在这里")
                )
            } else {
                List(exclusions) { application in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(application.name).font(.body.weight(.medium))
                            Text(application.bundleIdentifier)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("恢复扫描") { restore(application) }
                    }
                    .padding(.vertical, 5)
                    .listRowBackground(Color.clear)
                }
                .scrollContentBackground(.hidden)
                HStack {
                    Text("共排除 \(exclusions.count) 个应用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("全部恢复", role: .destructive, action: restoreAll)
                        .appActionControl()
                }
                .padding(16)
                .background(Color(nsColor: .windowBackgroundColor))
                .overlay(alignment: .top) { Divider() }
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red).padding(8)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { reload() }
    }

    private func reload() {
        do { exclusions = try repository.load() } catch { errorMessage = error.localizedDescription }
    }

    private func restore(_ application: ExcludedApplication) {
        do {
            try repository.remove(application.bundleIdentifier)
            exclusions.removeAll { $0.id == application.id }
        } catch { errorMessage = error.localizedDescription }
    }

    private func restoreAll() {
        do {
            try repository.removeAll()
            exclusions = []
        } catch { errorMessage = error.localizedDescription }
    }
}
