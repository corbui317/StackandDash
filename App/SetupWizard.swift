import AppKit
import StackKit
import SwiftUI

enum SetupStep: Int, CaseIterable {
    case welcome, connect, pick, keys, sidebar, done

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .connect: "Connect"
        case .pick: "Pick apps"
        case .keys: "Add keys"
        case .sidebar: "Sidebar"
        case .done: "Done"
        }
    }
}

/// The wizard's window. Closing it any way counts as Skip, and the main window takes over.
struct SetupWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var run = 0

    var body: some View {
        // A new id each time, so a re-run starts from the Welcome step.
        SetupWizard()
            .id(run)
            .frame(width: 640, height: 480)
            .onDisappear {
                run += 1
                model.endSetup(.skipped)
                openWindow(id: "main")
                NSApp.activate()
            }
    }
}

private struct SetupWizard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var step = SetupStep.welcome
    @State private var plan = WizardPlan(existing: [])
    @State private var detection = Detection()

    var body: some View {
        VStack(spacing: 0) {
            indicator.padding(16)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            footer.padding(16)
        }
        .onAppear { plan = WizardPlan(existing: model.instances) }
        // A separate view, so this alert doesn't shadow the certificate ones.
        .background {
            Color.clear.alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
    }

    private var indicator: some View {
        HStack(spacing: 14) {
            ForEach(SetupStep.allCases, id: \.self) { s in
                Label(s.title, systemImage: s.rawValue < step.rawValue ? "checkmark.circle.fill" : "\(s.rawValue + 1).circle\(s == step ? ".fill" : "")")
                    .font(.caption)
                    .foregroundStyle(s == step ? .primary : .secondary)
                    .accessibilityAddTraits(s == step ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            message("Welcome to StacknDash", symbol: "square.grid.2x2",
                    text: "Connect your server and apps, and they show up on one board. You can skip this and run it later from Settings.")
        case .connect:
            VStack(spacing: 4) {
                heading("Connect your server", "StacknDash lists its containers and picks out the apps it knows.")
                DetectFields(detection: detection)
                Button("I don't use these") { step = .keys }.buttonStyle(.link)
            }
        case .pick:
            picks
        case .keys:
            VStack(spacing: 4) {
                heading("Add keys", "Test each one, or leave it for later in Settings.")
                WizardKeys(plan: $plan)
            }
        case .sidebar:
            VStack(spacing: 4) {
                heading("Choose your sidebar", "The Board is always at the top. You can change this later in Settings.")
                Form {
                    ForEach(model.boardPrefs.sidebar.all) { SidebarToggle(item: $0) }
                }
                .formStyle(.grouped)
            }
        case .done:
            message("You're all set", symbol: "checkmark.circle",
                    text: "Run setup again any time from Settings to add more.")
        }
    }

    private func message(_ title: String, symbol: String, text: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(text)
        }
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.title2.weight(.semibold))
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
    }

    private var picks: some View {
        VStack(spacing: 4) {
            heading("Pick your apps", "Untick anything you don't want.")
            if plan.picks.isEmpty {
                message("No supported apps found", symbol: "magnifyingglass", text: "Continue to add your apps by hand.")
            } else {
                Form {
                    ForEach(plan.picks) { pick in
                        // Saved by an earlier Continue in this run; unticking it here would not remove it.
                        let saved = model.instances.contains { $0.id == pick.id }
                        Toggle(isOn: Binding(get: { pick.selected || pick.alreadyAdded }, set: { plan.setSelected($0, pick.id) })) {
                            Text(pick.draft.instance.name)
                            Text([pick.draft.instance.kind.displayName, pick.draft.instance.baseURL.absoluteString,
                                  pick.alreadyAdded || saved ? "Already added" : plan.isAnotherInstance(pick) ? "New instance" : nil]
                                .compactMap { $0 }.joined(separator: " · "))
                        }
                        .disabled(pick.alreadyAdded || saved)
                    }
                }
                .formStyle(.grouped)
            }
        }
    }

    private var footer: some View {
        HStack {
            if step == .welcome {
                Button("Skip") { dismissWindow(id: "setup") }.buttonStyle(.glass)
            } else {
                Button("Back") { move(-1) }.buttonStyle(.glass)
            }
            Spacer()
            Button(primaryTitle) { next() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(step == .connect && (detection.url == nil || detection.working))
        }
        .controlSize(.large)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .connect: detection.working ? "Looking…" : "Continue"
        case .done: "Done"
        default: "Continue"
        }
    }

    private func move(_ by: Int) {
        step = SetupStep(rawValue: step.rawValue + by) ?? step
    }

    private func next() {
        switch step {
        case .connect:
            detection.run(model) { drafts in
                // The user may have skipped ahead or gone back while it was looking.
                guard step == .connect else { return }
                plan.add(drafts)
                move(1)
            }
        case .keys:
            // Saving again after Back reuses the same ids, so nothing is added twice.
            for draft in plan.toSave {
                guard model.save(draft.instance, secret: draft.secret) else { return }
            }
            move(1)
        case .done:
            model.endSetup(.finished)
            dismissWindow(id: "setup")
        default:
            move(1)
        }
    }
}
