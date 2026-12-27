import StackKit
import SwiftUI

struct ProwlarrView: View {
    var body: some View {
        AppPage(kinds: [.prowlarr], app: "Prowlarr", data: \.prowlarr) { _, prowlarr in
            if !prowlarr.health.isEmpty || !prowlarr.indexers.isEmpty {
                PageSection {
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
