import SwiftUI

@main
struct StacknDashApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("StacknDash", id: "main") {
            RootView()
                .environment(model)
        }
        .defaultLaunchBehavior(model.launchesIntoSetup ? .suppressed : .automatic)
        Window("Set Up StacknDash", id: "setup") {
            SetupWindow()
                .environment(model)
        }
        .defaultLaunchBehavior(model.launchesIntoSetup ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        MenuBarExtra {
            MenuBarView()
                .environment(model)
        } label: {
            MenuBarIcon(health: model.snapshot.health)
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
