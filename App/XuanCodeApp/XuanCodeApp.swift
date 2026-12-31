import SwiftUI

@main
struct XuanCodeApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(appState)
                .tint(XCTheme.accent)
        }
    }
}
