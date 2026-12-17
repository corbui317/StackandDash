import StackKit
import SwiftUI

struct DetectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let found: ([DraftInstance]) -> Void
    @State private var source = DetectSource.komodo
    @State private var address = ""
    @State private var secret = ""
    @State private var error: String?
    @State private var working = false
    @State private var untrusted: String?
    @State private var pin: String?

    private var url: URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil else { return nil }
        return url
    }

    private func run() {
        guard let url else { return }
        working = true
        error = nil
        Task {
            switch await model.detect(source, at: url, secret: secret, certPin: pin) {
            case .found(let drafts):
                found(drafts)
                dismiss()
            case .untrustedCertificate(let fingerprint): untrusted = fingerprint
            case .failure(let message): error = message
            }
            working = false
        }
    }

    var body: some View {
        Form {
            Picker("Look in", selection: $source) {
                ForEach(DetectSource.allCases) { Text($0.rawValue).tag($0) }
            }
            TextField("Address", text: $address, prompt: Text(prompt))
            switch source {
            case .komodo:
                SecureField("API key", text: part($secret, 0))
                SecureField("API secret", text: part($secret, 1))
            case .portainer:
                SecureField("Access token", text: $secret)
            case .docker:
                EmptyView()
            }
            if let error {
                Label(error, systemImage: "xmark.octagon.fill").foregroundStyle(.red).textSelection(.enabled)
            }
            Text("These details are used once to list your containers and are not saved.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .onChange(of: source) { secret = ""; error = nil; pin = nil }
        .onChange(of: address) { pin = nil }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(working ? "Looking…" : "Find") { run() }.disabled(url == nil || working)
            }
        }
        .alert("Trust this certificate?", isPresented: Binding(get: { untrusted != nil }, set: { if !$0 { untrusted = nil } }), presenting: untrusted) { fingerprint in
            Button("Trust") {
                pin = fingerprint
                run()
            }
            Button("Cancel", role: .cancel) {}
        } message: { fingerprint in
            Text("This server uses a certificate your Mac doesn't trust. Only continue if this is your server.\n\nSHA-256: \(fingerprint)")
        }
    }

    private var prompt: String {
        switch source {
        case .komodo: "http://nas.local:9120"
        case .docker: "http://nas.local:2375"
        case .portainer: "https://nas.local:9443"
        }
    }
}
