import StackKit
import SwiftUI

struct RequestsView: View {
    var body: some View {
        AppPage(kinds: [.seerr], app: "Seerr or Overseerr", data: \.seerr) { instance, seerr in
            PageSection("Waiting for approval") {
                if seerr.pending.isEmpty {
                    Text("Nothing waiting").foregroundStyle(.secondary)
                }
                ForEach(seerr.pending) { PendingRow(instance: instance, request: $0) }
            }
            PageSection("Recent") {
                ForEach(seerr.recent) { request in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(request.title)
                            Text(request.requestedBy).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(request.state).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct PendingRow: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    let instance: InstanceSnapshot
    let request: MediaRequest

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(request.title)
                Text("Requested by \(request.requestedBy)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !model.isReadOnly(instance.id) {
                Button("Deny") { confirming = true }
                Button("Approve") { model.perform(.approveRequest(id: request.id), on: instance.id) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .confirmationDialog("Deny the request for \(request.title)?", isPresented: $confirming) {
            Button("Deny", role: .destructive) { model.perform(.declineRequest(id: request.id), on: instance.id) }
        } message: {
            Text("\(request.requestedBy) will see it as declined.")
        }
    }
}
