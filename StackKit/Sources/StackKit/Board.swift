import Foundation

/// The home screen as data: a section per server, a row per stack, a tile per container. Pure, built from the snapshot.
public struct Board: Equatable, Sendable {
    public var sections: [ServerSection]

    public struct ServerSection: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var host: String?
        public var online: Bool
        public var stacks: [StackRow]
        public var running: Int { stacks.reduce(0) { $0 + $1.running } }
        public var total: Int { stacks.reduce(0) { $0 + $1.total } }
    }

    public struct StackRow: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var tiles: [Tile]
        public var running: Int { tiles.filter(\.isRunning).count }
        public var total: Int { tiles.count }
    }

    public struct Tile: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var image: String
        public var status: String
        public var isRunning: Bool
        public var monogram: String
        /// The supported app this container runs, if any.
        public var kind: AppKind?
        /// One card per configured instance attached to this container. Empty for a basic tile.
        public var cards: [Card]
        public var isApp: Bool { !cards.isEmpty }
    }

    /// One configured instance on a tile.
    public struct Card: Equatable, Identifiable, Sendable {
        public var id: UUID
        public var name: String
        public var status: Status
        public var error: String?
        public var isDown: Bool
        public var figures: [Figure]
    }

    static let ungrouped = "Ungrouped"
    static let otherID = "other"
}

extension Snapshot {
    /// nil when there is nothing to show: no topology source and no supported instance.
    public var board: Board? {
        let apps = instances.filter { ![.portainer, .docker].contains($0.kind) }
        let topology = topology
        guard topology != nil || !apps.isEmpty else { return nil }
        func order(_ a: String, _ b: String) -> Bool { a.localizedCaseInsensitiveCompare(b) == .orderedAscending }

        var servers = (topology?.servers ?? []).map { ($0.id, $0.name, $0.host, $0.online) }
        // A container on a server the source didn't list still deserves a place on the board.
        for c in topology?.containers ?? [] where !servers.contains(where: { $0.0 == c.serverID }) {
            servers.append((c.serverID, c.serverID.split(separator: "/").last.map(String.init) ?? c.serverID, nil, true))
        }

        // Attach each instance to its container; what doesn't attach goes to "Other".
        var claimed: [String: [Board.Card]] = [:]
        var unattached: [InstanceSnapshot] = []
        for instance in apps {
            let host = instance.host.lowercased()
            let here = (topology?.containers ?? []).filter { c in
                claimed[c.id] == nil && servers.first { $0.0 == c.serverID }?.2?.lowercased() == host
                    && Detector.match(image: c.image)?.kind == instance.kind
            }
            let exact = here.first { c in c.ports.contains { $0.publicPort == instance.port || ($0.publicPort == nil && $0.privatePort == instance.port) } }
            let guess = here.first { c in c.ports.isEmpty && Detector.match(image: c.image)?.port == instance.port }
            if let c = exact ?? guess { claimed[c.id] = [Board.Card(instance)] } else { unattached.append(instance) }
        }

        var sections = servers.map { id, name, host, online in
            let byStack = Dictionary(grouping: (topology?.containers ?? []).filter { $0.serverID == id }, by: { $0.stack ?? Board.ungrouped })
            let stacks = byStack.keys.sorted { a, b in
                if a == Board.ungrouped || b == Board.ungrouped { return b == Board.ungrouped && a != Board.ungrouped }
                return order(a, b)
            }.map { stack in
                Board.StackRow(
                    id: "\(id)/\(stack)", name: stack,
                    tiles: byStack[stack]!.map { Board.Tile($0, cards: claimed[$0.id] ?? []) }.sorted { order($0.name, $1.name) })
            }
            return Board.ServerSection(id: id, name: name, host: host, online: online, stacks: stacks)
        }.sorted { order($0.name, $1.name) }

        if !unattached.isEmpty {
            let tiles = unattached.map { Board.Tile(app: $0) }.sorted { order($0.name, $1.name) }
            sections.append(.init(id: Board.otherID, name: "Other", host: nil, online: true,
                                  stacks: [.init(id: "\(Board.otherID)/apps", name: "Apps not found on a server", tiles: tiles)]))
        }
        return Board(sections: sections)
    }
}

extension Board.Card {
    init(_ i: InstanceSnapshot) {
        self.init(id: i.id, name: i.name, status: i.status, error: i.error, isDown: i.isDown, figures: i.error == nil || i.data != nil ? i.figures : [])
    }
}

extension Board.Tile {
    init(_ c: TopologyData.Container, cards: [Board.Card] = []) {
        self.init(id: c.id, name: cards.first?.name ?? c.name, image: c.image, status: c.status.isEmpty ? c.state : c.status,
                  isRunning: c.isRunning, monogram: Self.monogram(cards.first?.name ?? c.name),
                  kind: Detector.match(image: c.image)?.kind, cards: cards)
    }

    /// An instance with no container to sit on.
    init(app i: InstanceSnapshot) {
        self.init(id: "app/\(i.id)", name: i.name, image: "", status: "", isRunning: !i.isDown, monogram: Self.monogram(i.name),
                  kind: i.kind, cards: [Board.Card(i)])
    }

    /// Up to two capitals: "plex" -> "P", "radarr-4k" -> "R4".
    static func monogram(_ name: String) -> String {
        let words = name.split { !$0.isLetter && !$0.isNumber }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }
}
