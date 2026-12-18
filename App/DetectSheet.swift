import StackKit
import SwiftUI

/// What the user typed to look for apps on a server, and how the looking went. Nothing here is saved.
@MainActor @Observable
final class Detection {
    var source = DetectSource.komodo { didSet { secret = ""; error = nil; pin = nil } }
    var address = "" { didSet { pin = nil } }
    var secret = ""
    var error: String?
    var working = false
    var untrusted: String?
    private var pin: String?
    private var found: (([DraftInstance], DraftInstance) -> Void)?

    var url: URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil else { return nil }
        return url
    }

    /// `found` also gets the server that was looked in, with what was entered for it.
    func run(_ model: AppModel, found: @escaping ([DraftInstance], DraftInstance) -> Void) {
        guard let url, !working else { return }
        self.found = found
        working = true
        error = nil
        // Taken now: the fields can be edited while it looks.
        let (source, secret, pin) = (source, secret, pin)
        Task {
            switch await model.detect(source, at: url, secret: secret, certPin: pin) {
            case .found(let drafts):
                // The closure holds the view that holds this object; let both go.
                self.found = nil
                found(drafts, source.server(at: url, secret: secret, certPin: pin))
            case .untrustedCertificate(let fingerprint): untrusted = fingerprint
            case .failure(let message): error = message
            }
            working = false
        }
    }

    func trust(_ fingerprint: String, _ model: AppModel) {
        pin = fingerprint
        if let found { run(model, found: found) }
    }
}

struct DetectFields: View {
    @Environment(AppModel.self) private var model
    @Bindable var detection: Detection

    var body: some View {
        Form {
            Picker("Look in", selection: $detection.source) {
                ForEach(DetectSource.allCases) { Text($0.rawValue).tag($0) }
            }
            TextField("Address", text: $detection.address, prompt: Text(prompt))
            switch detection.source {
            case .komodo:
                SecureField("API key", text: part($detection.secret, 0))
                SecureField("API secret", text: part($detection.secret, 1))
            case .portainer:
                SecureField("Access token", text: $detection.secret)
            case .docker:
                EmptyView()
            }
            if let error = detection.error {
                Label(error, systemImage: "xmark.octagon.fill").foregroundStyle(.red).textSelection(.enabled)
            }
            Text("These details are used once to list your containers and are not saved.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .alert("Trust this certificate?", isPresented: Binding(get: { detection.untrusted != nil }, set: { if !$0 { detection.untrusted = nil } }), presenting: detection.untrusted) { fingerprint in
            Button("Trust") { detection.trust(fingerprint, model) }
            Button("Cancel", role: .cancel) {}
        } message: { fingerprint in
            Text("This server uses a certificate your Mac doesn't trust. Only continue if this is your server.\n\nSHA-256: \(fingerprint)")
        }
    }

    private var prompt: String {
        switch detection.source {
        case .komodo: "http://nas.local:9120"
        case .docker: "http://nas.local:2375"
        case .portainer: "https://nas.local:9443"
        }
    }
}

struct DetectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let found: ([DraftInstance]) -> Void
    @State private var detection = Detection()

    var body: some View {
        DetectFields(detection: detection)
            .frame(width: 440)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(detection.working ? "Looking…" : "Find") {
                        detection.run(model) { drafts, _ in
                            found(drafts)
                            dismiss()
                        }
                    }
                    .disabled(detection.url == nil || detection.working)
                }
            }
    }
}
