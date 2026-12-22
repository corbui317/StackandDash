import Foundation

/// The home screen as data: a section per server, a row per stack, a tile per container. Pure, built from the snapshot.
public struct Board: Equatable, Sendable {
    public var sections: [ServerSection]
    /// Names of topology sources (Komodo, Portainer, Docker) that are down; they have no card of their own.
    public var downSources: [String] = []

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
        /// Set when the board is filtered, so the counts still cover the whole stack.
        var counted: [Tile]?
        public var running: Int { (counted ?? tiles).filter(\.isRunning).count }
        public var total: Int { (counted ?? tiles).count }
        public var hasInfrastructure: Bool { (counted ?? tiles).contains { $0.isInfrastructure } }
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
        /// How to restart this container; nil unless a Komodo source manages it.
        public var restart: RestartTarget?
        /// False when the machine it runs on may be off, so what it last reported can't be trusted.
        var serverOnline = true

        /// Databases, caches, proxies and helpers: things a stack needs but nobody looks at. A configured app never counts.
        public var isInfrastructure: Bool {
            guard !isApp else { return false }
            let base = image.split(separator: "/").last.map { $0.split(separator: ":").first.map(String.init) ?? "" }?.lowercased() ?? ""
            return Self.infrastructure.contains { base.hasPrefix($0) }
        }
        static let infrastructure = ["postgres", "mariadb", "mysql", "mongo", "redis", "valkey", "memcached", "traefik", "caddy",
                                     "watchtower", "haproxy", "nginx-proxy-manager", "cloudflared", "docker-socket-proxy"]

        /// What the user flips through: "All" first when there is more than one instance.
        public var deck: [Card] { cards.count > 1 ? [Card.all(cards)] + cards : cards }
        /// Any instance down, even one that isn't on top.
        public var anyProblem: Bool { cards.contains { $0.isDown } }
        /// The one health rule, read by the Problems filter, the menu bar and the Stack widget.
        /// Red when the server is offline, the container stopped or an instance down; yellow when an instance is unwell.
        public var health: Health {
            if !serverOnline || !isRunning || cards.contains(where: \.isDown) { return .red }
            return cards.allSatisfy { $0.status == .ok } ? .green : .yellow
        }
    }

    /// The Komodo instance that can restart a container, and what to ask it.
    public struct RestartTarget: Equatable, Sendable {
        public var instance: UUID
        public var action: Action
    }

    /// One configured instance on a tile.
    public struct Card: Equatable, Identifiable, Sendable {
        /// The instance's id, or "all" for the combined card.
        public var id: String
        public var name: String
        public var status: Status
        public var error: String?
        public var isDown: Bool
        public var figures: [Figure]
    }

    /// Every stack with the server it runs on, in board order. What a widget lets the user pick from.
    public var stacks: [(server: String, stack: StackRow)] { sections.flatMap { s in s.stacks.map { (s.name, $0) } } }
    public func stack(id: String) -> StackRow? { stacks.first { $0.stack.id == id }?.stack }

    /// One thing that needs a look.
    public struct Problem: Equatable, Identifiable, Sendable {
        public var id: String
        public var server: String
        public var stack: String
        public var name: String
        public var state: String
        /// "server > stack: name state".
        public var line: String {
            server.isEmpty ? "\(name) \(state)" : stack.isEmpty ? "\(server) \(state)" : "\(server) > \(stack): \(name) \(state)"
        }
    }

    /// Stopped containers and apps that are down or unwell, with where they live.
    public var problems: [Problem] { problems(hiding: []) }

    /// Hiding a tile silences it, except for an app that is down: that is an outage, and the menu bar dot stays red for it.
    public func problems(hiding hidden: Set<String>) -> [Problem] {
        let sources = downSources.map { Problem(id: "source/\($0)", server: "", stack: "", name: $0, state: "is down") }
        return sources + sections.flatMap { section -> [Problem] in
            // A machine that may be off says nothing reliable about what runs on it.
            if !section.online { return [Problem(id: "offline/\(section.id)", server: section.name, stack: "", name: "", state: "is offline")] }
            return section.stacks.flatMap { stack in
                stack.tiles.flatMap { tile -> [Problem] in
                    func problem(_ id: String, _ name: String, _ state: String) -> Problem {
                        Problem(id: id, server: section.name, stack: stack.name, name: name, state: state)
                    }
                    guard tile.health != .green else { return [] }
                    let isHidden = hidden.contains(tile.id)
                    let found = tile.cards.compactMap { card in
                        card.isDown ? problem("\(tile.id)/\(card.id)", card.name, "is down")
                            : card.status != .ok && !isHidden ? problem("\(tile.id)/\(card.id)", card.name, "needs attention") : nil
                    }
                    if found.isEmpty && !tile.isRunning && !isHidden { return [problem(tile.id, tile.name, "is stopped")] }
                    return found
                }
            }
        }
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

        let komodoSources = Set(instances.filter { $0.kind == .komodo }.map(\.id))
        func restartTarget(_ c: TopologyData.Container) -> Board.RestartTarget? {
            guard komodoSources.contains(c.source) else { return nil }
            let prefix = c.source.uuidString + "/"
            let server = c.serverID.hasPrefix(prefix) ? String(c.serverID.dropFirst(prefix.count)) : c.serverID
            return .init(instance: c.source, action: .restartContainer(server: server, name: c.name))
        }
        let (claimed, unattached) = Self.link(apps, in: topology, hostOf: { id in servers.first { $0.0 == id }?.2 })

        var sections = servers.map { id, name, host, online in
            let byStack = Dictionary(grouping: (topology?.containers ?? []).filter { $0.serverID == id }, by: { $0.stack ?? Board.ungrouped })
            let stacks = byStack.keys.sorted { a, b in
                if a == Board.ungrouped || b == Board.ungrouped { return b == Board.ungrouped && a != Board.ungrouped }
                return order(a, b)
            }.map { stack in
                Board.StackRow(
                    id: "\(id)/\(stack)", name: stack,
                    tiles: Board.Tile.decks(byStack[stack]!.map { Board.Tile($0, cards: claimed[$0.id] ?? [], restart: restartTarget($0)) }, in: "\(id)/\(stack)")
                        .sorted { order($0.name, $1.name) })
            }
            var section = Board.ServerSection(id: id, name: name, host: host, online: online, stacks: stacks)
            if !online {
                for s in section.stacks.indices {
                    for t in section.stacks[s].tiles.indices { section.stacks[s].tiles[t].serverOnline = false }
                }
            }
            return section
        }.sorted { order($0.name, $1.name) }

        if !unattached.isEmpty {
            let tiles = Board.Tile.decks(unattached.map { Board.Tile(app: $0) }, in: "\(Board.otherID)/apps").sorted { order($0.name, $1.name) }
            sections.append(.init(id: Board.otherID, name: "Other", host: nil, online: true,
                                  stacks: [.init(id: "\(Board.otherID)/apps", name: "Apps not found on a server", tiles: tiles)]))
        }
        let down = instances.filter { AppKind.topologySources.contains($0.kind) && $0.isDown }.map(\.name)
        return Board(sections: sections, downSources: down)
    }
}

extension Snapshot {
    /// Attach each instance to the container it runs in; what doesn't attach is returned apart.
    static func link(_ apps: [InstanceSnapshot], in topology: TopologyData?, hostOf: (String) -> String?) -> (claimed: [String: [Board.Card]], unattached: [InstanceSnapshot]) {
        var claimed: [String: [Board.Card]] = [:]
        var unattached: [InstanceSnapshot] = []
        for instance in apps {
            let host = instance.host.lowercased()
            let here = (topology?.containers ?? []).filter { c in
                claimed[c.id] == nil && hostOf(c.serverID)?.lowercased() == host
                    && Detector.match(image: c.image)?.kind == instance.kind
            }
            let exact = here.first { c in c.ports.contains { $0.publicPort == instance.port || ($0.publicPort == nil && $0.privatePort == instance.port) } }
            let guess = here.first { c in c.ports.isEmpty && Detector.match(image: c.image)?.port == instance.port }
            if let c = exact ?? guess { claimed[c.id] = [Board.Card(instance)] } else { unattached.append(instance) }
        }
        return (claimed, unattached)
    }
}

extension Board.Card {
    /// The combined card of a deck. Cards that can't be reached don't count, unless none can.
    static func all(_ cards: [Board.Card]) -> Board.Card {
        let live = cards.filter { $0.error == nil }
        let counted = live.isEmpty ? cards : live
        let labels = counted.first?.figures.map(\.label) ?? []
        let worst = cards.max { $0.status.severity < $1.status.severity }?.status ?? .ok
        return Board.Card(
            id: "all", name: "All", status: worst, error: nil, isDown: cards.contains { $0.isDown },
            figures: labels.compactMap { label in Figure.combine(counted.compactMap { $0.figures.first { $0.label == label } }) })
    }

    init(_ i: InstanceSnapshot) {
        self.init(id: i.id.uuidString, name: i.name, status: i.status, error: i.error, isDown: i.isDown, figures: i.error == nil || i.data != nil ? i.figures : [])
    }
}

extension Board.Tile {
    init(_ c: TopologyData.Container, cards: [Board.Card] = [], restart: Board.RestartTarget? = nil) {
        defer { self.restart = restart }
        self.init(id: c.id, name: cards.first?.name ?? c.name, image: c.image, status: c.status.isEmpty ? c.state : c.status,
                  isRunning: c.isRunning, monogram: Self.monogram(cards.first?.name ?? c.name),
                  kind: Detector.match(image: c.image)?.kind, cards: cards)
    }

    /// Several instances of one app in the same place become one tile with a deck of cards.
    static func decks(_ tiles: [Board.Tile], in place: String) -> [Board.Tile] {
        var out: [Board.Tile] = []
        for tile in tiles {
            guard tile.isApp, let kind = tile.kind else { out.append(tile); continue }
            let id = "deck/\(place)/\(kind.rawValue)"
            if let i = out.firstIndex(where: { $0.id == id }) {
                out[i].cards = (out[i].cards + tile.cards).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                out[i].isRunning = out[i].isRunning && tile.isRunning
            } else if tiles.filter({ $0.isApp && $0.kind == kind }).count > 1 {
                var merged = tile
                merged.id = id
                merged.name = kind.displayName
                merged.monogram = monogram(kind.displayName)
                out.append(merged)
            } else {
                out.append(tile)
            }
        }
        return out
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
