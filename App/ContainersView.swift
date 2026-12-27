import StackKit
import SwiftUI

struct ContainersView: View {
    var body: some View {
        AppPage(kinds: AppKind.topologySources, app: "Komodo, Portainer or Docker Engine", data: { $0 }) { instance, data in
            if let komodo = data.komodo {
                PageSection("Stacks") {
                    ForEach(komodo.stacks) { stack in
                        RestartableRow(instance: instance, name: stack.name, detail: stack.state,
                                       running: stack.state == "running", updateAvailable: stack.updateAvailable,
                                       action: .restartStack(id: stack.id))
                    }
                }
            }
            if !instance.listedContainers.isEmpty {
                PageSection(data.komodo == nil ? nil : "Containers") {
                    ForEach(instance.listedContainers) { row in
                        let c = row.container
                        RestartableRow(instance: instance, name: c.name,
                                       detail: [row.server, c.status.isEmpty ? c.state : c.status].compactMap { $0 }.joined(separator: " · "),
                                       running: c.isRunning, updateAvailable: c.updateAvailable == true,
                                       action: row.restart)
                    }
                }
            }
        }
    }
}

struct RestartableRow: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    let instance: InstanceSnapshot
    let name: String
    let detail: String
    let running: Bool
    let updateAvailable: Bool
    /// nil when the source can't restart it.
    let action: Action?

    var body: some View {
        HStack {
            Image(systemName: running ? "play.circle.fill" : "stop.circle.fill")
                .foregroundStyle(running ? .green : .red)
                .accessibilityLabel(running ? "Running" : "Not running")
            VStack(alignment: .leading) {
                Text(name)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if updateAvailable {
                Label("Update available", systemImage: "arrow.up.circle").font(.caption).foregroundStyle(.orange)
            }
            if action != nil, !model.isReadOnly(instance.id) {
                Button("Restart") { confirming = true }
            }
        }
        .confirmationDialog("Restart \(name)?", isPresented: $confirming) {
            Button("Restart", role: .destructive) { if let action { model.perform(action, on: instance.id) } }
        } message: {
            Text("It will be unavailable for a moment while it restarts.")
        }
    }
}
