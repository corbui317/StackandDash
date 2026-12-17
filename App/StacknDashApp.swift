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
