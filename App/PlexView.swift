import StackKit
import SwiftUI

struct PlexView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let instances = model.snapshot.instances.filter { $0.kind == .plex }
        List {
            if instances.isEmpty {
                Text("Add a Plex service in Settings.").foregroundStyle(.secondary)
            }
            ForEach(instances) { instance in
                InstanceSection(instance: instance) { data in
                    if let plex = data.plex {
                        Text("Now playing").font(.headline)
                        if plex.streams.isEmpty {
                            Text("Nobody is watching").foregroundStyle(.secondary)
                        }
                        ForEach(plex.streams) { StreamRow(instance: instance, stream: $0) }
                        Text("Libraries").font(.headline).padding(.top, 6)
                        ForEach(plex.libraries) { library in
                            HStack {
                                Text(library.title)
                                Spacer()
                                if !model.isReadOnly(instance.id) {
                                    Button("Scan") { model.perform(.scanLibrary(key: library.id), on: instance.id) }
                                }
                            }
                        }
                        Text("Recently added").font(.headline).padding(.top, 6)
                        ForEach(plex.recentlyAdded) { Text($0.title) }
                    }
                }
            }
        }
    }
}

struct StreamRow: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    let instance: InstanceSnapshot
    let stream: PlexData.Stream

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(stream.title).lineLimit(1)
                Spacer()
                if !model.isReadOnly(instance.id) {
                    Button("Stop") { confirming = true }
                }
            }
            ProgressView(value: min(max(stream.progress, 0), 1))
                .accessibilityLabel("\(stream.title) progress")
            Text("\(stream.user) · \(stream.quality)").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .confirmationDialog("Stop \(stream.user)'s stream?", isPresented: $confirming) {
            Button("Stop stream", role: .destructive) { model.perform(.stopStream(sessionID: stream.id), on: instance.id) }
        } message: {
            Text("\(stream.title) will stop playing on their device.")
        }
    }
}
