import StackKit
import SwiftUI

extension Health {
    var color: Color {
        switch self {
        case .green: .green
        case .yellow: .yellow
        case .red: .red
        }
    }
}

extension Snapshot {
    var healthSummary: String {
        let down = instances.filter(\.isDown).count
        if down > 0 { return down == 1 ? "1 service is down" : "\(down) services are down" }
        let attention = instances.filter { $0.status != .ok }.count
        if attention > 0 { return attention == 1 ? "1 service needs attention" : "\(attention) services need attention" }
        return "All services are OK"
    }
}

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    let open: (Page) -> Void

    var body: some View {
        let snapshot = model.snapshot
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12, alignment: .top)], spacing: 12) {
                Tile(title: "Health", symbol: "heart") {
                    HStack {
                        Circle().fill(snapshot.health.color).frame(width: 10, height: 10)
                        Text(snapshot.healthSummary)
                    }
                    ForEach(snapshot.instances) { instance in
                        HStack(spacing: 4) {
                            StatusDot(instance: instance)
                            Text(instance.name).lineLimit(1)
                        }
                    }
                }
                if has(.plex) {
                    Tile(title: "Active streams", symbol: "play.tv", open: { open(.plex) }) {
                        let streams = snapshot.streams
                        if streams.isEmpty { Text("Nobody is watching").foregroundStyle(.secondary) }
                        ForEach(streams.prefix(5)) { s in
                            Text("\(s.item.user): \(s.item.title)").lineLimit(1)
                        }
                    }
                }
                if !snapshot.arrInstances.isEmpty {
                    Tile(title: "Queue", symbol: "arrow.down.circle", open: { open(.downloads) }) {
                        let queue = snapshot.queue()
                        if queue.isEmpty { Text("Nothing downloading").foregroundStyle(.secondary) }
                        ForEach(queue.prefix(5)) { q in
                            LabeledContent(q.item.title, value: q.item.progress.formatted(.percent.precision(.fractionLength(0))))
                                .lineLimit(1)
                        }
                        if queue.count > 5 { Text("and \(queue.count - 5) more").foregroundStyle(.secondary) }
                    }
                }
                if has(.glances) {
                    Tile(title: "System load", symbol: "gauge.with.dots.needle.50percent", open: { open(.system) }) {
                        ForEach(snapshot.instances.filter { $0.kind == .glances }) { instance in
                            if let load = instance.data?.glances {
                                LabeledContent(instance.name, value: "CPU \(Int(load.cpu.rounded()))% · Memory \(Int(load.memory.rounded()))%")
                                    .opacity(instance.error == nil ? 1 : 0.5)
                            } else {
                                LabeledContent(instance.name, value: instance.status.label)
                            }
                        }
                    }
                }
                if has(.seerr) {
                    Tile(title: "Requests", symbol: "tray.and.arrow.down", open: { open(.requests) }) {
                        let waiting = snapshot.instances.reduce(0) { $0 + ($1.data?.seerr?.pending.count ?? 0) }
                        Text(waiting == 0 ? "Nothing waiting" : "\(waiting) waiting for approval")
                    }
                }
                if has(.komodo) {
                    Tile(title: "Containers", symbol: "shippingbox", open: { open(.containers) }) {
                        let containers = snapshot.instances.flatMap { $0.data?.komodo?.containers ?? [] }
                        Text("\(containers.filter { $0.state == "running" }.count) of \(containers.count) running")
                    }
                }
                if has(.prowlarr) {
                    Tile(title: "Indexers", symbol: "magnifyingglass", open: { open(.indexers) }) {
                        let failing = snapshot.instances.flatMap { $0.data?.prowlarr?.indexers ?? [] }.filter { $0.state == .failing }.count
                        Text(failing == 0 ? "No failing indexers" : "\(failing) failing")
                    }
                }
                if has(.tautulli) {
                    Tile(title: "Watch history", symbol: "clock.arrow.circlepath", open: { open(.history) }) {
                        let plays = snapshot.instances.reduce(0) { $0 + ($1.data?.tautulli?.totalPlays ?? 0) }
                        Text("\(plays.formatted()) plays")
                    }
                }
            }
            .padding()
        }
    }

    private func has(_ kind: AppKind) -> Bool {
        model.snapshot.instances.contains { $0.kind == kind }
    }
}

struct Tile<Content: View>: View {
    let title: String
    let symbol: String
    var open: (() -> Void)?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: symbol).font(.headline)
                Spacer()
                if let open {
                    Button("Show \(title)", systemImage: "chevron.right", action: open)
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
        .onTapGesture { open?() }
    }
}
