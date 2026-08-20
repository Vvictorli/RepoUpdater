import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("通用", systemImage: "gearshape") }
            GitHubSettingsView()
                .tabItem { Label("GitHub", systemImage: "key") }
            ExclusionsSettingsView()
                .tabItem { Label("排除项", systemImage: "eye.slash") }
            AboutSettingsView()
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 590, height: 500)
    }
}
