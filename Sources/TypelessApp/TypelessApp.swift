import SwiftUI

@main
struct TypelessApp: App {
    @StateObject private var coordinator = DictationCoordinator()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(coordinator)
                .onOpenURL { url in
                    coordinator.handleIncomingURL(url)
                }
        }
    }
}
