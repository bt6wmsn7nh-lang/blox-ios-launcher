// Blox Launcher for iOS — app entry.
import SwiftUI

@main
struct BloxLauncherApp: App {
    @StateObject private var model = LauncherModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
    }
}
