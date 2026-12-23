import StackKit
import SwiftUI

extension Status {
    var color: Color {
        switch self {
        case .ok: .green
        case .slow: .yellow
        case .authFailed: .orange
        case .unreachable: .red
        }
    }
    var label: String {
        switch self {
        case .ok: "OK"
        case .slow: "Slow"
        case .authFailed: "Authentication failed"
        case .unreachable: "Unreachable"
        }
    }
}

struct HostBanner: View {
    let host: String

    var body: some View {
        Label("Can't reach \(host). None of the services on it are answering.", systemImage: "wifi.exclamationmark")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.red.opacity(0.12))
    }
}

/// A list section for one instance: status dot in the header, stale data greyed with its as-of time.
struct InstanceSection<Content: View>: View {
    @Environment(AppModel.self) private var model
    let instance: InstanceSnapshot
    @ViewBuilder let content: (IntegrationData) -> Content

    var body: some View {
        Section {
            if let data = instance.data {
                content(data).opacity(instance.error == nil ? 1 : 0.5)
            }
        } header: {
            HStack(spacing: 6) {
                StatusDot(instance: instance)
                Text(instance.name)
                if instance.error != nil, let asOf = instance.asOf {
                    Text("as of \(asOf.formatted(date: .abbreviated, time: .shortened))").foregroundStyle(.secondary)
                }
                if let error = instance.error, !model.snapshot.unreachableHosts.contains(instance.host) {
                    Text(error).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

/// The frame of an app's own page: what to add if there is none, else one section per instance with its data.
/// Opened from an instance's card, it is that instance alone.
struct AppPage<AppData, Content: View>: View {
    @Environment(AppModel.self) private var model
    let kinds: [AppKind]
    /// What the empty page says to add.
    let app: String
    let data: (IntegrationData) -> AppData?
    @ViewBuilder let content: (InstanceSnapshot, AppData) -> Content

    var body: some View {
        let only = model.navigation.instance
        let instances = model.snapshot.instances.filter { kinds.contains($0.kind) && (only == nil || $0.id == only) }
        List {
            if instances.isEmpty {
                Text("Add a \(app) service in Settings.").foregroundStyle(.secondary)
            }
            ForEach(instances) { instance in
                InstanceSection(instance: instance) { all in
                    if let own = data(all) { content(instance, own) }
                }
                // A header alone would leave an instance's page all but blank.
                if only != nil, instance.data == nil {
                    Text(instance.error ?? instance.status.label).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }
}

struct StatusDot: View {
    @Environment(AppModel.self) private var model
    let instance: InstanceSnapshot
    @State private var showing = false
    @State private var connection = ConnectionTest()
    /// The key last tested with, read when the button is pressed.
    @State private var key = ""
    @State private var keyError: String?

    private var settings: Instance? { model.instances.first { $0.id == instance.id } }

    var body: some View {
        Button {
            connection = ConnectionTest()
            keyError = nil
            showing = true
        } label: {
            Circle().fill(instance.status.color).frame(width: 9, height: 9).padding(3).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(instance.status.label)
        .accessibilityLabel("\(instance.name): \(instance.status.label)")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 10) {
                Text(instance.status.label).font(.headline)
                if let error = instance.error {
                    Text(error).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                if let settings {
                    TestResultLabel(
                        result: keyError.map(TestResult.failure) ?? connection.result(for: settings, secret: key),
                        untrusted: "The server's certificate is not trusted. Edit this service in Settings and press Test to review it."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                Button(connection.running ? "Testing…" : "Test again") {
                    guard let settings else { return }
                    Task {
                        do {
                            key = try model.key(for: settings)
                            keyError = nil
                            await connection.run(model, settings, secret: key)
                        } catch { keyError = error.localizedDescription }
                        await model.refresh()
                    }
                }
                .disabled(connection.running)
            }
            .padding()
            .frame(width: 280, alignment: .leading)
        }
    }
}

extension Health {
    var color: Color {
        switch self {
        case .green: .green
        case .yellow: .yellow
        case .red: .red
        }
    }
}
