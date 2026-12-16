import SwiftUI

@main
struct StacknDashApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("StacknDash", id: "main") {
            RootView()
                .environment(model)
        }
        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
