import StackKit
import SwiftUI

struct ProwlarrView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let instances = model.snapshot.instances.filter { $0.kind == .prowlarr }
        List {
            if instances.isEmpty {
                Text("Add a Prowlarr service in Settings.").foregroundStyle(.secondary)
            }
            ForEach(instances) { instance in
                InstanceSection(instance: instance) { data in
                    if let prowlarr = data.prowlarr {
                        ForEach(prowlarr.health, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                        }
                        ForEach(prowlarr.indexers) { indexer in
                            HStack {
                                Text(indexer.name)
                                Spacer()
                                switch indexer.state {
                                case .healthy:
                                    Label("Healthy", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                                case .disabled:
                                    Label("Disabled", systemImage: "pause.circle").foregroundStyle(.secondary)
                                case .failing:
                                    Label(indexer.lastFailure.map { "Failed \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Failing", systemImage: "xmark.circle.fill").foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
