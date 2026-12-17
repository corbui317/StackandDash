import Foundation

public enum Health: String, Codable, Sendable {
    case green, yellow, red
}

extension Snapshot {
    /// Red when anything is down, yellow when anything is not fully OK, otherwise green.
    public var health: Health {
        if instances.contains(where: \.isDown) { return .red }
        return instances.allSatisfy { $0.status == .ok } ? .green : .yellow
    }

    /// Live Plex streams across all reachable instances.
    public var streams: [Tagged<PlexData.Stream>] {
        instances.filter { $0.error == nil }.flatMap { instance in
            (instance.data?.plex?.streams ?? []).map { Tagged(instance: instance, item: $0) }
        }
    }
}
