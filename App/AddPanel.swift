import StackKit
import SwiftUI

/// What "+" opens, one sheet at a time.
enum AddStep: Identifiable {
    case panel, detect
    case review(DraftReview)
    case editor(Instance)

    var id: String {
        switch self {
        case .panel: "panel"
        case .detect: "detect"
        case .review(let review): review.id.uuidString
        case .editor(let instance): instance.id.uuidString
        }
    }
}

struct AddSheets: ViewModifier {
    @Binding var step: AddStep?
    /// Shown once the current sheet has fully closed; two sheets can't swap in one step.
    @State private var next: AddStep?

    func body(content: Content) -> some View {
        content.sheet(item: $step, onDismiss: { step = next; next = nil }) { current in
            switch current {
            case .panel: AddPanel { next = $0; step = nil }
            case .detect: DetectSheet { next = .review(DraftReview(drafts: $0)) }
            case .review(let review): DraftReviewSheet(review: review)
            case .editor(let instance): InstanceEditor(instance: instance)
            }
        }
    }
}

/// Everything that can be put on the Instances page.
struct AddPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let open: (AddStep) -> Void

    var body: some View {
        let offPage = model.boardPrefs.instanceLayout.offPage(model.instances.map(\.id))
        Form {
            Section("Not on the page") {
                if offPage.isEmpty {
                    Text("Every connected service is on the page.").foregroundStyle(.secondary)
                }
                ForEach(model.instances.filter { offPage.contains($0.id) }) { instance in
                    row(instance.name, instance.kind.displayName) { model.changeLayout { $0.addBack(instance.id, in: $1) } }
                }
            }
            Section("Found on your servers") {
                if model.suggestions.isEmpty {
                    Text("Nothing new found.").foregroundStyle(.secondary)
                }
                ForEach(model.suggestions) { suggestion in
                    row(suggestion.draft.instance.name, "\(suggestion.draft.instance.kind.displayName) on \(suggestion.server)") {
                        open(.review(DraftReview(drafts: [suggestion.draft])))
                    }
                }
                Button("Find Services…") { open(.detect) }
            }
            Section {
                AddByHandMenu(title: "Add by hand") { open(.editor($0)) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 440)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }

    private func row(_ name: String, _ detail: String, add: @escaping () -> Void) -> some View {
        LabeledContent {
            Button("Add", action: add).accessibilityLabel("Add \(name)")
        } label: {
            Text(name)
            Text(detail)
        }
    }
}
