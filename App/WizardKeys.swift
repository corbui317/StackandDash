import StackKit
import SwiftUI

/// The "Add keys" step: a card per app to be added, plus the other two ways of adding apps.
struct WizardKeys: View {
    @Environment(AppModel.self) private var model
    @Binding var plan: AddPlan
    @State private var byHand: Instance?
    @State private var picking = false
    @State private var note: String?

    var body: some View {
        VStack(spacing: 4) {
            Form {
                if plan.cards(existing: model.instances).isEmpty {
                    Text("No apps to add yet. Add one below, or continue without any.").foregroundStyle(.secondary)
                }
                ForEach(plan.cards(existing: model.instances)) { draft in
                    KeyCard(draft: draft) { plan.update($0) }
                }
                if let note {
                    Text(note).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Menu("Add an app by hand") {
                    ForEach(AppKind.allCases) { kind in
                        Button(kind.displayName) { byHand = Instance(name: kind.displayName, kind: kind, baseURL: URL(string: "http://")!) }
                    }
                }
                .fixedSize()
                Button("Import from Homepage…") { picking = true }
            }
        }
        .sheet(item: $byHand) { instance in
            InstanceEditor(instance: instance) { add([$0], byHand: true) }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.yaml]) { picked in
            if let result = model.readHomepage(picked) { add(result.drafts, skipped: result.skipped) }
        }
    }

    private func add(_ drafts: [DraftInstance], skipped: [String] = [], byHand: Bool = false) {
        let known = plan.add(drafts, existing: model.instances, select: true, byHand: byHand)
        var lines: [String] = []
        if !known.isEmpty { lines.append("Already added: \(known.joined(separator: ", "))") }
        if !skipped.isEmpty { lines.append("Skipped: \(skipped.joined(separator: ", "))") }
        note = lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

private struct KeyCard: View {
    @Environment(AppModel.self) private var model
    let draft: DraftInstance
    let update: (DraftInstance) -> Void
    @State private var connection = ConnectionTest()

    var body: some View {
        Section {
            LabeledContent {
                Text("\(draft.instance.kind.displayName) · \(draft.instance.baseURL.absoluteString)")
            } label: {
                Text(draft.instance.name).font(.headline)
            }
            SecretFields(kind: draft.instance.kind, secret: Binding(get: { draft.secret }, set: {
                var edited = draft
                edited.secret = $0
                update(edited)
            }))
            HStack(alignment: .firstTextBaseline) {
                Text(draft.instance.kind.keyHint).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(connection.running ? "Testing…" : "Test") { test(draft) }
                    .disabled(connection.running)
                    .accessibilityLabel("Test \(draft.instance.name)")
            }
            TestResultLabel(result: connection.result(for: draft.instance, secret: draft.secret))
        }
        .trustCertificateAlert(connection.untrusted(for: draft.instance, secret: draft.secret)) { fingerprint in
            var trusted = draft
            trusted.instance.certPin = fingerprint
            update(trusted)
            test(trusted)
        }
    }

    private func test(_ candidate: DraftInstance) {
        Task { await connection.run(model, candidate.instance, secret: candidate.secret) }
    }
}
