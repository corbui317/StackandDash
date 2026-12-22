import StackKit
import SwiftUI

struct DraftReview: Identifiable {
    let id = UUID()
    var plan = AddPlan()
    var skipped: [String]

    init(drafts: [DraftInstance], skipped: [String] = []) {
        plan.add(drafts, existing: [])
        self.skipped = skipped
    }
}

/// Lets the user check imported or detected services, fill in missing keys and pick which to add.
struct DraftReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var review: DraftReview

    var body: some View {
        Form {
            if review.plan.picks.isEmpty {
                Text("No supported services were found.").foregroundStyle(.secondary)
            }
            ForEach(review.plan.picks) { section($0) }
            if !review.skipped.isEmpty {
                Section("Skipped") {
                    ForEach(Array(review.skipped.enumerated()), id: \.offset) { Text($0.element) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    if model.add(review.plan.toSave(existing: model.instances)) { dismiss() }
                }
                .disabled(review.plan.toSave(existing: model.instances).isEmpty)
            }
        }
    }

    private func section(_ pick: AddPlan.Pick) -> some View {
        let added = review.plan.isAdded(pick, existing: model.instances)
        let draft = Binding(get: { pick.draft }, set: { review.plan.update($0) })
        let kind = pick.draft.instance.kind
        return Section {
            Toggle(isOn: Binding(get: { pick.selected || added }, set: { review.plan.setSelected($0, pick.id) })) {
                Text("Add \(kind.displayName)")
                if added { Text("Already added") }
            }
            .disabled(added)
            TextField("Name", text: draft.instance.name).disabled(added)
            LabeledContent("Address", value: pick.draft.instance.baseURL.absoluteString)
            if !added {
                SecretFields(kind: kind, secret: draft.secret)
                if pick.selected && !kind.canSignIn(with: pick.draft.secret) {
                    Text("Not added until you enter its key.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Two-part secrets (key + secret, username + password) are stored as one Keychain item, one part per line.
func part(_ secret: Binding<String>, _ index: Int) -> Binding<String> {
    @Sendable func parts() -> [String] {
        let p = secret.wrappedValue.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return p.count == 2 ? p : [p.first ?? "", ""]
    }
    return Binding {
        parts()[index]
    } set: {
        var p = parts()
        p[index] = $0.replacingOccurrences(of: "\n", with: "")
        secret.wrappedValue = p.joined(separator: "\n")
    }
}
