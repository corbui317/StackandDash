import StackKit
import SwiftUI

struct SidebarSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section("Shown, drag to reorder") {
                    ForEach(model.sidebarItems) { SidebarToggle(item: $0) }
                        .onMove { from, to in
                            var items = model.sidebarItems
                            items.move(fromOffsets: from, toOffset: to)
                            model.changeSidebar { $0.reorder(items) }
                        }
                }
                Section("Hidden") {
                    ForEach(model.hiddenSidebarItems) { item in
                        HStack {
                            Label(item.title, systemImage: item.symbol)
                            Spacer()
                            Button("Add back") { model.changeSidebar { $0.add(item) } }
                                .accessibilityLabel("Add back \(item.title)")
                        }
                    }
                }
            }
            Divider()
            HStack {
                Text("Instances and Board are always at the top.").foregroundStyle(.secondary)
                Spacer()
                Button("Reset to Default") { model.changeSidebar { $0.reset() } }
            }
            .padding(12)
        }
    }
}

/// One sidebar item with its on/off switch, for Settings and the wizard.
struct SidebarToggle: View {
    @Environment(AppModel.self) private var model
    let item: SidebarItem

    var body: some View {
        Toggle(isOn: Binding(get: { model.sidebarItems.contains(item) }, set: { on in
            if on { model.changeSidebar { $0.add(item) } } else { model.changeSidebar { $0.remove(item) } }
        })) {
            Label(item.title, systemImage: item.symbol).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}
