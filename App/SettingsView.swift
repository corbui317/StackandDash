import StackKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var editing: Instance?
    @State private var deleting: Instance?
    @State private var picking = false
    @State private var review: DraftReview?
    @State private var detecting = false
    @State private var detected: DraftReview?

    private var general: some View {
        Form {
            LaunchAtLoginToggle()
            Toggle("Download app icons", isOn: Binding(get: { model.boardPrefs.downloadIcons }, set: { model.setDownloadIcons($0) }))
        }
        .formStyle(.grouped)
    }

    private var setup: some View {
        ContentUnavailableView {
            Label("Setup", systemImage: "wand.and.stars")
        } description: {
            Text("Find apps on your server and add their keys. Running setup again only adds: your services and keys are never changed or removed.")
        } actions: {
            Button("Run Setup Again") {
                openWindow(id: "setup")
                NSApp.activate()
            }
        }
    }

    private var services: some View {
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
                Button("Find Services…") { detecting = true }
                Button("Import from Homepage…") { picking = true }
                Spacer()
            }
            .padding(12)
        }
    }

    var body: some View {
        @Bindable var model = model
        TabView {
            Tab("General", systemImage: "gearshape") { general }
            Tab("Services", systemImage: "server.rack") { services }
            Tab("Sidebar", systemImage: "sidebar.left") { SidebarSettings() }
            Tab("Setup", systemImage: "wand.and.stars") { setup }
        }
        .frame(width: 600, height: 440)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.yaml]) { picked in
            if let result = model.readHomepage(picked) { review = DraftReview(drafts: result.drafts, skipped: result.skipped) }
        }
        .sheet(item: $review) { DraftReviewSheet(review: $0) }
        // The review opens only after the detect sheet has fully closed; two sheets can't swap in one step.
        .sheet(isPresented: $detecting, onDismiss: { review = detected; detected = nil }) {
            DetectSheet { detected = DraftReview(drafts: $0) }
        }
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
    /// Set by the wizard, which collects apps and saves them all on Continue.
    var collect: ((DraftInstance) -> Void)?
    @State private var address = ""
    @State private var secret = ""
    @State private var result: TestResult?
    @State private var testing = false
    @State private var untrusted: String?
    /// Why the stored key couldn't be shown, if it couldn't.
    @State private var keyError: String?

    /// The empty field stands for a key that couldn't be read, not for one the user cleared.
    private var keyUnread: Bool { keyError != nil && secret.allSatisfy(\.isWhitespace) }

    private func test() {
        guard let candidate = parsed else { return }
        testing = true
        Task {
            result = await model.test(candidate, secret: secret)
            if case .untrustedCertificate(let fingerprint) = result { untrusted = fingerprint }
            testing = false
        }
    }

    private var parsed: Instance? {
        let text = address.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil,
              !instance.name.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        var out = instance
        // A pin belongs to one server; a new address starts over.
        if instance.baseURL.host != url.host || instance.baseURL.port != url.port { out.certPin = nil }
        out.baseURL = url
        return out
    }

    var body: some View {
        Form {
            TextField("Name", text: $instance.name)
            TextField("Address", text: $address, prompt: Text("http://nas.local:7878"))
            SecretFields(kind: instance.kind, secret: $secret)
            if let keyError {
                Label("\(keyError) Saving keeps the stored key unless you type a new one.", systemImage: "lock.trianglebadge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            Toggle("Read-only", isOn: $instance.readOnly)
            if instance.certPin != nil {
                LabeledContent("Trusted certificate") {
                    Button("Forget certificate") { instance.certPin = nil }
                }
            }
            NotificationToggles(instance: $instance)
            TestResultLabel(result: result)
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem {
                Button(testing ? "Testing…" : "Test") { test() }
                .disabled(parsed == nil || testing || keyUnread)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let candidate = parsed else { return }
                    if let collect {
                        collect(DraftInstance(instance: candidate, secret: secret))
                        dismiss()
                    } else if model.save(candidate, secret: secret, keyUnread: keyUnread) {
                        dismiss()
                    }
                }
                .disabled(parsed == nil)
            }
        }
        .trustCertificateAlert($untrusted) { fingerprint in
            if let candidate = parsed {
                instance.baseURL = candidate.baseURL
                instance.certPin = fingerprint
                test()
            }
        }
        .onAppear {
            if instance.baseURL.host != nil { address = instance.baseURL.absoluteString }
            do { secret = try model.key(for: instance) } catch { keyError = error.localizedDescription }
        }
    }
}

/// The fields an app of this kind signs in with.
struct SecretFields: View {
    let kind: AppKind
    @Binding var secret: String

    var body: some View {
        switch kind {
        case .glances:
            TextField("Username (optional)", text: part($secret, 0))
            SecureField("Password (optional)", text: part($secret, 1))
        case .komodo:
            SecureField("API key", text: part($secret, 0))
            SecureField("API secret", text: part($secret, 1))
        case .docker:
            EmptyView()
        default:
            SecureField(kind == .plex ? "Plex token" : kind == .portainer ? "Access token" : "API key", text: $secret)
        }
    }
}

struct TestResultLabel: View {
    let result: TestResult?

    var body: some View {
        switch result {
        case .success:
            Label("Connection works", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failure(let message):
            Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red).textSelection(.enabled)
        case .untrustedCertificate:
            Label("The server's certificate is not trusted yet.", systemImage: "lock.trianglebadge.exclamationmark").foregroundStyle(.orange)
        case nil:
            EmptyView()
        }
    }
}

extension View {
    func trustCertificateAlert(_ fingerprint: Binding<String?>, trust: @escaping (String) -> Void) -> some View {
        alert("Trust this certificate?", isPresented: Binding(get: { fingerprint.wrappedValue != nil }, set: { if !$0 { fingerprint.wrappedValue = nil } }), presenting: fingerprint.wrappedValue) { value in
            Button("Trust") { trust(value) }
            Button("Cancel", role: .cancel) {}
        } message: { value in
            Text("This server uses a certificate your Mac doesn't trust, which is normal for a self-signed one. Only continue if this is your server. StacknDash will accept this certificate and no other.\n\nSHA-256: \(value)")
        }
    }
}
