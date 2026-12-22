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

    /// The menu bar's problem list. Without a board (only topology sources that never answered) it is what is down.
    public func menuProblems(hiding hidden: Set<String>) -> [Board.Problem] {
        board?.problems(hiding: hidden)
            ?? instances.filter(\.isDown).map { Board.Problem(id: "source/\($0.id)", server: "", stack: "", name: $0.name, state: "is down") }
    }

    /// The menu bar's headline. It never says all is OK above a list of problems.
    public func healthSummary(hiding hidden: Set<String>) -> String {
        func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
        let down = instances.filter(\.isDown).count
        if down > 0 { return count(down, "service is down", "services are down") }
        let attention = instances.filter { $0.status != .ok }.count
        if attention > 0 { return count(attention, "service needs attention", "services need attention") }
        let sections = board?.sections ?? []
        let offline = sections.filter { !$0.online }.count
        if offline > 0 { return count(offline, "server is offline", "servers are offline") }
        let stopped = sections.flatMap(\.stacks).flatMap(\.tiles).filter { !$0.isRunning && !hidden.contains($0.id) }.count
        if stopped > 0 { return count(stopped, "container is stopped", "containers are stopped") }
        return "All services are OK"
    }

    /// Live Plex streams across all reachable instances.
    public var streams: [Tagged<PlexData.Stream>] {
        instances.filter { $0.error == nil }.flatMap { instance in
            (instance.data?.plex?.streams ?? []).map { Tagged(instance: instance, item: $0) }
        }
    }
}
