import StackKit
import SwiftUI

struct DownloadsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(model.snapshot.instances) { instance in
                if let arr = instance.data?.arr {
                    Section(instance.name) {
                        if arr.queue.isEmpty {
                            Text("Nothing downloading").foregroundStyle(.secondary)
                        }
                        ForEach(arr.queue) { QueueRow(item: $0) }
                    }
                } else if let error = instance.error {
                    Section(instance.name) {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct QueueRow: View {
    let item: QueueItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.title).lineLimit(1)
                if item.warning {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                        .accessibilityLabel("Needs attention")
                }
                Spacer()
                Text(item.timeLeft ?? item.state).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: min(max(item.progress, 0), 1))
                .accessibilityLabel("\(item.title) progress")
            Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .padding(.vertical, 2)
    }
}
