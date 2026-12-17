import Foundation

/// A supported app found running on a server that StacknDash isn't watching yet.
public struct Suggestion: Equatable, Identifiable, Sendable {
    /// Stable across container re-creates: "<server id>/<container name>".
    public var id: String
    public var server: String
    public var draft: DraftInstance
}

extension Snapshot {
    /// Supported containers with no configured instance, minus the ones the user dismissed.
    /// Derived from the latest topology, so containers that go away stop being suggested.
    public func suggestions(dismissed: Set<String>) -> [Suggestion] {
        guard let topology else { return [] }
        let apps = instances.filter { ![.portainer, .docker].contains($0.kind) }
        let hosts = Dictionary(topology.servers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let (claimed, _) = Self.link(apps, in: topology, hostOf: { hosts[$0]?.host })
        return topology.containers.compactMap { c in
            let id = "\(c.serverID)/\(c.name)"
            guard claimed[c.id] == nil, !dismissed.contains(id), let server = hosts[c.serverID], let host = server.host,
                  let match = Detector.match(image: c.image) else { return nil }
            let port = c.ports.first { $0.privatePort == match.port && $0.publicPort != nil }?.publicPort ?? match.port
            // Already configured by hand, just not linkable to this container.
            if apps.contains(where: { $0.kind == match.kind && $0.host.lowercased() == host.lowercased() && $0.port == port }) { return nil }
            var parts = URLComponents()
            parts.scheme = "http"
            parts.host = host
            parts.port = port
            guard let url = parts.url else { return nil }
            return Suggestion(id: id, server: server.name,
                              draft: DraftInstance(instance: Instance(name: c.name, kind: match.kind, baseURL: url), secret: ""))
        }.sorted { $0.draft.instance.name.localizedCaseInsensitiveCompare($1.draft.instance.name) == .orderedAscending }
    }
}
