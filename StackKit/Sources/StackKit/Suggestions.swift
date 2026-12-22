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
                  let draft = Detector.draft(for: c, host: host) else { return nil }
            // Already configured by hand, just not linkable to this container.
            // A snapshot keeps no path, which a found app doesn't have either.
            if apps.contains(where: { app in app.port.map { ServiceAddress(kind: app.kind, host: app.host, port: $0).matches(draft.instance.service) } ?? false }) { return nil }
            return Suggestion(id: id, server: server.name, draft: draft)
        }.sorted { $0.draft.instance.name.localizedCaseInsensitiveCompare($1.draft.instance.name) == .orderedAscending }
    }
}
