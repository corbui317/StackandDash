import Foundation

/// A number shown on a tile: "Queue 3", "Running 12 of 14", "CPU 13%".
public struct Figure: Codable, Equatable, Sendable {
    public enum Style: String, Codable, Sendable { case count, percent, warnings }

    public var label: String
    public var value: Double
    /// Set for "x of y" figures.
    public var total: Double?
    public var style: Style

    public var text: String {
        switch style {
        case .count: total.map { "\(Int(value)) of \(Int($0))" } ?? "\(Int(value))"
        case .percent: "\(Int(value.rounded()))%"
        case .warnings: value == 0 ? "OK" : value == 1 ? "1 warning" : "\(Int(value)) warnings"
        }
    }

    static func count(_ label: String, _ value: Int, of total: Int? = nil) -> Figure {
        Figure(label: label, value: Double(value), total: total.map(Double.init), style: .count)
    }

    /// Several instances as one: counts add up, percentages average.
    static func combine(_ figures: [Figure]) -> Figure? {
        guard let first = figures.first else { return nil }
        let sum = figures.reduce(0) { $0 + $1.value }
        switch first.style {
        case .percent: return Figure(label: first.label, value: sum / Double(figures.count), total: nil, style: .percent)
        default:
            let totals = figures.compactMap(\.total)
            return Figure(label: first.label, value: sum, total: totals.isEmpty ? nil : totals.reduce(0, +), style: first.style)
        }
    }
}

extension InstanceSnapshot {
    /// One or two key numbers for this instance's tile. Empty when there is no data.
    public var figures: [Figure] {
        guard let data else { return [] }
        switch kind {
        case .radarr, .sonarr:
            guard let arr = data.arr else { return [] }
            return [.count("Queue", arr.queue.count), Figure(label: "Health", value: Double(arr.health.count), total: nil, style: .warnings)]
        case .komodo:
            guard let k = data.komodo else { return [] }
            let running = k.containers.filter { $0.state == "running" }.count
            return [.count("Running", running, of: k.containers.count), .count("Updates", k.containers.filter(\.updateAvailable).count)]
        case .plex:
            guard let p = data.plex else { return [] }
            return [.count("Streams", p.streams.count), .count("Libraries", p.libraries.count)]
        case .seerr:
            guard let s = data.seerr else { return [] }
            return [.count("Pending", s.pending.count), .count("Recent", s.recent.count)]
        case .tautulli:
            guard let t = data.tautulli else { return [] }
            return [.count("Plays", t.totalPlays), .count("Users", t.topUsers.count)]
        case .prowlarr:
            guard let p = data.prowlarr else { return [] }
            let usable = p.indexers.filter { $0.state != .disabled }
            return [.count("Indexers", usable.filter { $0.state == .healthy }.count, of: usable.count), .count("Failing", usable.filter { $0.state == .failing }.count)]
        case .glances:
            guard let g = data.glances else { return [] }
            return [Figure(label: "CPU", value: g.cpu, total: nil, style: .percent), Figure(label: "RAM", value: g.memory, total: nil, style: .percent)]
        case .portainer, .docker:
            return []
        }
    }
}
