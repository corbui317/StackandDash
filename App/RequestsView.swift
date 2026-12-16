import StackKit
import SwiftUI

struct RequestsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let instances = model.snapshot.instances.filter { $0.kind == .seerr }
        List {
            if instances.isEmpty {
                Text("Add a Seerr or Overseerr service in Settings.").foregroundStyle(.secondary)
            }
            ForEach(instances) { instance in
                InstanceSection(instance: instance) { data in
                    if let seerr = data.seerr {
                        Text("Waiting for approval").font(.headline)
                        if seerr.pending.isEmpty {
                            Text("Nothing waiting").foregroundStyle(.secondary)
                        }
                        ForEach(seerr.pending) { PendingRow(instance: instance, request: $0) }
                        Text("Recent").font(.headline).padding(.top, 6)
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
