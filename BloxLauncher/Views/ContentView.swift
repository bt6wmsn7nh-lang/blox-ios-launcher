// Blox Launcher for iOS — root view.
//
// The login gate, iOS-style: the login screen shows until the
// launcher knows who you are, then the library. Nothing else
// switches views. The game opens as a full-screen sheet (the
// iOS equivalent of the PC launcher's game window).
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: LauncherModel

    var body: some View {
        Group {
            if model.isSignedIn {
                LibraryView()
            } else {
                LoginView()
            }
        }
        .fullScreenCover(item: $model.gameTarget) { target in
            GameView(target: target)
                .environmentObject(model)
        }
        .task {
            // Cold start with a saved session: straight to the
            // library, with a version check (same as the PC
            // launcher's did-finish-load path).
            if model.isSignedIn {
                await model.checkForUpdates()
            }
        }
    }
}
