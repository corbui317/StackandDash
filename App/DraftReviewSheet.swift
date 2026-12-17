import StackKit
import SwiftUI

struct DraftReview: Identifiable {
    let id = UUID()
    var drafts: [DraftInstance]
    var skipped: [String] = []
}

/// Lets the user check imported or detected services, fill in missing keys and pick which to add.
struct DraftReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var review: DraftReview
    @State private var excluded: Set<UUID> = []

    var body: some View {
        Form {
            if review.drafts.isEmpty {
                Text("No supported services were found.").foregroundStyle(.secondary)
            }
            ForEach($review.drafts) { $draft in
                Section {
                    Toggle("Add \(draft.instance.kind.displayName)", isOn: Binding(
                        get: { !excluded.contains(draft.id) },
                        set: { if $0 { excluded.remove(draft.id) } else { excluded.insert(draft.id) } }))
                    TextField("Name", text: $draft.instance.name)
                    LabeledContent("Address", value: draft.instance.baseURL.absoluteString)
                    switch draft.instance.kind {
                    case .komodo:
                        SecureField("API key", text: part($draft.secret, 0))
                        SecureField("API secret", text: part($draft.secret, 1))
                    case .glances:
                        TextField("Username (optional)", text: part($draft.secret, 0))
                        SecureField("Password (optional)", text: part($draft.secret, 1))
                    case .plex:
                        SecureField("Plex token", text: $draft.secret)
                    default:
                        SecureField("API key", text: $draft.secret)
                    }
                }
            }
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
                    let chosen = review.drafts.filter { !excluded.contains($0.id) }
                    if chosen.allSatisfy({ model.save($0.instance, secret: $0.secret) }) { dismiss() }
                }
                .disabled(review.drafts.allSatisfy { excluded.contains($0.id) })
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
