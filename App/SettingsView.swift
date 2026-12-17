import StackKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Instance?
    @State private var deleting: Instance?

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            List {
                Section("Services") {
                    if model.instances.isEmpty {
                        Text("No services yet").foregroundStyle(.secondary)
                    }
                    ForEach(model.instances) { instance in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(instance.name)
                                Text("\(instance.kind.displayName) · \(instance.baseURL.absoluteString)")
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button("Edit") { editing = instance }
                            Button("Delete", role: .destructive) { deleting = instance }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Menu("Add Service") {
                    ForEach(AppKind.allCases) { kind in
                        Button(kind.displayName) {
                            editing = Instance(name: kind.displayName, kind: kind, baseURL: URL(string: "http://")!)
                        }
                    }
                }
                .fixedSize()
                Spacer()
            }
            .padding(12)
        }
        .frame(width: 540, height: 400)
        .sheet(item: $editing) { InstanceEditor(instance: $0) }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "this service")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { instance in
            Button("Delete", role: .destructive) { model.delete(instance) }
        } message: { _ in
            Text("Its address and saved key are removed from this Mac. The service itself is not touched.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct InstanceEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var instance: Instance
    @State private var address = ""
    @State private var secret = ""
    @State private var result: TestResult?
    @State private var testing = false

    private var parsed: Instance? {
        let text = address.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil,
              !instance.name.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        var out = instance
        out.baseURL = url
        return out
    }

    /// Komodo needs a key and a secret; both are stored as one Keychain item, one per line.
    private func part(_ index: Int) -> Binding<String> {
        func parts() -> [String] {
            let p = secret.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            return p.count == 2 ? p : [p.first ?? "", ""]
        }
        return Binding {
            parts()[index]
        } set: {
            var p = parts()
            p[index] = $0.replacingOccurrences(of: "\n", with: "")
            secret = p.joined(separator: "\n")
        }
    }

    var body: some View {
        Form {
            TextField("Name", text: $instance.name)
            TextField("Address", text: $address, prompt: Text("http://nas.local:7878"))
            if instance.kind == .glances {
                TextField("Username (optional)", text: part(0))
                SecureField("Password (optional)", text: part(1))
            } else if instance.kind == .komodo {
                SecureField("API key", text: part(0))
                SecureField("API secret", text: part(1))
            } else {
                SecureField(instance.kind == .plex ? "Plex token" : "API key", text: $secret)
            }
            Toggle("Read-only", isOn: $instance.readOnly)
            switch result {
            case .success:
                Label("Connection works", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failure(let message):
                Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red).textSelection(.enabled)
            case nil:
                EmptyView()
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem {
                Button(testing ? "Testing…" : "Test") {
                    guard let candidate = parsed else { return }
                    testing = true
                    Task {
                        result = await model.test(candidate, secret: secret)
                        testing = false
                    }
                }
                .disabled(parsed == nil || testing)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if let candidate = parsed, model.save(candidate, secret: secret) { dismiss() }
                }
                .disabled(parsed == nil)
            }
        }
        .onAppear {
            if instance.baseURL.host != nil { address = instance.baseURL.absoluteString }
            secret = model.secret(for: instance)
        }
    }
}
