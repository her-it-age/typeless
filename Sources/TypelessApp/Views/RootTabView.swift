import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var coordinator: DictationCoordinator
    @State private var selectedTab: Tab = .home

    enum Tab: Hashable {
        case home
        case dictionary
        case guide
        case settings
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(onOpenSettings: { selectedTab = .settings })
                .tabItem {
                    Label("홈", systemImage: "waveform.circle.fill")
                }
                .tag(Tab.home)

            DictionaryView()
                .tabItem {
                    Label("개인 사전", systemImage: "text.book.closed.fill")
                }
                .tag(Tab.dictionary)

            SetupGuideView(onOpenSettingsTab: { selectedTab = .settings })
                .tabItem {
                    Label("키보드 설정", systemImage: "keyboard.badge.ellipsis")
                }
                .tag(Tab.guide)

            SettingsView()
                .tabItem {
                    Label("설정", systemImage: "gearshape.fill")
                }
                .tag(Tab.settings)
        }
        .onChange(of: coordinator.openSettingsTabRequestCount) { _, _ in
            selectedTab = .settings
        }
    }
}
