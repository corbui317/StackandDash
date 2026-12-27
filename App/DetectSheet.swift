import StackKit
import SwiftUI

/// What the user typed to look for apps on a server, and how the looking went. The wizard saves the server; Find Services doesn't.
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
    private var task: Task<Void, Never>?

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
        task = Task {
            let result = await model.detect(source, at: url, secret: secret, certPin: pin)
            // Cancelled: whoever asked has gone, and must not hear back.
            guard !Task.isCancelled else { return }
            switch result {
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

    func cancel() {
        task?.cancel()
        found = nil
        working = false
    }

    func trust(_ fingerprint: String, _ model: AppModel) {
        pin = fingerprint
        if let found { run(model, found: found) }
    }
}

struct DetectFields: View {
    @Environment(AppModel.self) private var model
    @Bindable var detection: Detection
    /// The wizard adds the server it looked in; Find Services forgets it.
    var savesServer = false

    var body: some View {
        Form {
            Picker("Look in", selection: $detection.source) {
                ForEach(DetectSource.allCases) { Text($0.rawValue).tag($0) }
            }
            TextField("Address", text: $detection.address, prompt: Text(prompt))
            SecretFields(kind: detection.source.kind, secret: $detection.secret)
            if let error = detection.error {
                Label(error, systemImage: "xmark.octagon.fill").foregroundStyle(.red).textSelection(.enabled)
            }
            Text(note)
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .trustCertificateAlert($detection.untrusted) { detection.trust($0, model) }
    }

    private var note: String {
        if !savesServer { return "These details are used once to list your containers and are not saved." }
        let key = detection.source == .docker ? "" : ", its key saved in your Keychain"
        return "A server that's new here is added with your apps\(key), unless you untick it."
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
            .onDisappear { detection.cancel() }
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
