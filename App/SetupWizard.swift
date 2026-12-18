import AppKit
import StackKit
import SwiftUI

enum SetupStep: Int, CaseIterable {
    case welcome, done

    var title: String {
        switch self {
        case .welcome: "Welcome"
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

    var body: some View {
        VStack(spacing: 0) {
            indicator.padding(16)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            footer.padding(16)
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

    private var footer: some View {
        HStack {
            if step == .welcome {
                Button("Skip") { dismissWindow(id: "setup") }.buttonStyle(.glass)
            } else {
                Button("Back") { move(-1) }.buttonStyle(.glass)
            }
            Spacer()
            Button(step == .welcome ? "Get Started" : step == .done ? "Done" : "Continue") { next() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
    }

    private func move(_ by: Int) {
        step = SetupStep(rawValue: step.rawValue + by) ?? step
    }

    private func next() {
        guard step == .done else { return move(1) }
        model.endSetup(.finished)
        dismissWindow(id: "setup")
    }
}
