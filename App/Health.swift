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

struct StatusDot: View {
    @Environment(AppModel.self) private var model
    let instance: InstanceSnapshot
    @State private var showing = false
    @State private var testing = false
    @State private var result: TestResult?

    var body: some View {
        Button {
            result = nil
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
                switch result {
                case .success: Text("Connection works").foregroundStyle(.green)
                case .failure(let message): Text(message).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                case .untrustedCertificate: Text("The server's certificate is not trusted. Edit this service in Settings and press Test to review it.").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                case nil: EmptyView()
                }
                Button(testing ? "Testing…" : "Test again") {
                    guard let settings = model.instances.first(where: { $0.id == instance.id }) else { return }
                    testing = true
                    Task {
                        do {
                            result = await model.test(settings, secret: try model.key(for: settings))
                        } catch { result = .failure(error.localizedDescription) }
                        testing = false
                        await model.refresh()
                    }
                }
                .disabled(testing)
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

extension Snapshot {
    var healthSummary: String {
        let down = instances.filter(\.isDown).count
        if down > 0 { return down == 1 ? "1 service is down" : "\(down) services are down" }
        let attention = instances.filter { $0.status != .ok }.count
        if attention > 0 { return attention == 1 ? "1 service needs attention" : "\(attention) services need attention" }
        return "All services are OK"
    }
}
