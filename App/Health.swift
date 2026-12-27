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

/// One instance's status dot and name, with how old its data is and what went wrong.
struct InstanceHeader: View {
    @Environment(AppModel.self) private var model
    let instance: InstanceSnapshot

    var body: some View {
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

/// The frame of every page of panels. No GlassEffectContainer: in dark mode it smudges grey into the gaps between them.
struct PanelPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) { content }
                .padding(20)
        }
        .labeledContentStyle(SpreadLabeledContentStyle())
    }
}

/// An app's own page: what to add if there is none, else a header and panels for each instance.
/// Opened from an instance's widget or card, it is that instance alone.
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
        PanelPage {
            if instances.isEmpty {
                // A widget can be opened before the first check has put its instance in the snapshot.
                Text(only == nil ? "Add a \(app) service in Settings." : WidgetContent.waiting.activity)
                    .foregroundStyle(.secondary).glassPanel()
            }
            ForEach(instances) { instance in
                InstanceHeader(instance: instance).font(.headline).glassPanel()
                if let all = instance.data {
                    // Old data, from before the last check failed.
                    if let own = data(all) { content(instance, own).opacity(instance.error == nil ? 1 : 0.5) }
                } else {
                    Text(instance.error ?? instance.status.label).foregroundStyle(.secondary).textSelection(.enabled).glassPanel()
                }
            }
        }
        // One instance's page and the app's full page are different places: neither keeps the other's scroll.
        .id(only)
    }
}

/// A glass panel of rows under an optional heading. The rows are lazy, as a list of containers can be long.
struct PageSection<Content: View>: View {
    private let title: String?
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline) }
            LazyVStack(alignment: .leading, spacing: 10) { content }
        }
        .glassPanel()
    }
}

extension View {
    /// A full-width pane of clear glass.
    func glassPanel() -> some View {
        padding(14).frame(maxWidth: .infinity, alignment: .leading).clearGlass(in: RoundedRectangle(cornerRadius: 22))
    }
}

/// Label on the left, value on the right.
struct SpreadLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            configuration.content.foregroundStyle(.secondary)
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
