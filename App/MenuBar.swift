import AppKit
import ServiceManagement
import StackKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Before any window shows, so none flashes in the other appearance.
    func applicationWillFinishLaunching(_ notification: Notification) { SharedStore.standard().loadTheme().apply() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

extension Theme {
    /// Puts every window of the app in this theme: main, sheets, popovers, alerts, Settings, setup and the menu bar panel.
    @MainActor func apply() { NSApp?.appearance = NSAppearance(named: self == .dark ? .darkAqua : .aqua) }
}

struct MenuBarIcon: View {
    let health: Health

    var body: some View {
        Image(nsImage: dot).accessibilityLabel("StacknDash: \(health.rawValue)")
    }

    // Menu bar images are tinted as templates by default, which would hide the color.
    private var dot: NSImage {
        let color: NSColor = switch health {
        case .green: .systemGreen
        case .yellow: .systemYellow
        case .red: .systemRed
        }
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let snapshot = model.snapshot
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(snapshot.health.color).frame(width: 9, height: 9)
                Text(model.instances.isEmpty ? "No services yet" : snapshot.healthSummary(hiding: model.boardPrefs.hiddenTiles)).font(.headline)
            }
            let problems = snapshot.menuProblems(hiding: model.boardPrefs.hiddenTiles)
            if !problems.isEmpty {
                section("Problems") {
                    ForEach(problems.prefix(8)) { Text($0.line).foregroundStyle(.red).lineLimit(1) }
                    if problems.count > 8 { Text("and \(problems.count - 8) more").foregroundStyle(.secondary) }
                }
            }
            let streams = snapshot.streams
            if !streams.isEmpty {
                section("Streams") {
                    ForEach(streams.prefix(5)) { Text("\($0.item.user): \($0.item.title)").lineLimit(1) }
                }
            }
            let queue = snapshot.queue()
            if !queue.isEmpty {
                section("Queue (\(queue.count))") {
                    ForEach(queue.prefix(5)) { entry in
                        HStack {
                            Text(entry.item.title).lineLimit(1)
                            Spacer()
                            Text(entry.item.progress.formatted(.percent.precision(.fractionLength(0))))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            Divider()
            HStack {
                Button("Open StacknDash") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                SettingsLink { Text("Settings…") }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 320)
        // Also said here: the menu bar's panel may follow the menu bar rather than the app's appearance.
        .preferredColorScheme(model.boardPrefs.theme.colorScheme)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            content()
        }
    }
}

struct LaunchAtLoginToggle: View {
    @Environment(AppModel.self) private var model
    @State private var enabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Launch at login", isOn: Binding(get: { enabled }, set: { on in
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                model.errorMessage = "Could not change Launch at login: \(error.localizedDescription)"
            }
            enabled = SMAppService.mainApp.status == .enabled
        }))
    }
}
