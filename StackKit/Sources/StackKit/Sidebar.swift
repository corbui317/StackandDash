import Foundation

/// The pages, and the Servers group, that can be shown in the sidebar under the Board, in default order.
public enum SidebarItem: String, Codable, CaseIterable, Sendable, Identifiable {
    case servers, downloads, calendar, libraryHealth, containers, streams, indexers, requests, history, system

    public var id: String { rawValue }

    /// Where a card on the board leads.
    public init?(kind: AppKind?) {
        guard let kind, let item = Self.allCases.first(where: { $0.kinds.contains(kind) }) else { return nil }
        self = item
    }

    /// Adding any of these apps shows the item. The Servers group follows topology instead.
    var kinds: Set<AppKind> {
        switch self {
        case .servers: []
        case .downloads, .calendar, .libraryHealth: [.sonarr, .radarr]
        case .containers: [.komodo, .portainer, .docker]
        case .streams: [.plex]
        case .indexers: [.prowlarr]
        case .requests: [.seerr]
        case .history: [.tautulli]
        case .system: [.glances]
        }
    }
}

/// The user's choices about the sidebar. An item shows when added by hand, or when it applies and wasn't removed by hand.
public struct SidebarLayout: Codable, Equatable, Sendable {
    /// Only what the user has arranged; everything else falls into its default place.
    public private(set) var order: [SidebarItem] = []
    public private(set) var removed: Set<SidebarItem> = []
    public private(set) var added: Set<SidebarItem> = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func items(_ key: CodingKeys) throws -> [SidebarItem] {
            try (c.decodeIfPresent([String].self, forKey: key) ?? []).compactMap(SidebarItem.init)
        }
        order = try items(.order)
        removed = try Set(items(.removed))
        added = try Set(items(.added))
    }

    /// Every item, shown or not, in the user's order.
    public var all: [SidebarItem] {
        var out = order
        let defaults = SidebarItem.allCases
        for (i, item) in defaults.enumerated() where !out.contains(item) {
            let before = defaults[..<i].last { out.contains($0) }
            out.insert(item, at: before.flatMap { out.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
        return out
    }

    private func shows(_ item: SidebarItem, _ kinds: Set<AppKind>, _ hasServers: Bool) -> Bool {
        if added.contains(item) { return true }
        return !removed.contains(item) && (item == .servers ? hasServers : !item.kinds.isDisjoint(with: kinds))
    }

    public func visible(kinds: Set<AppKind>, hasServers: Bool) -> [SidebarItem] {
        all.filter { shows($0, kinds, hasServers) }
    }

    public func hidden(kinds: Set<AppKind>, hasServers: Bool) -> [SidebarItem] {
        all.filter { !shows($0, kinds, hasServers) }
    }

    public mutating func add(_ item: SidebarItem) {
        removed.remove(item)
        added.insert(item)
    }

    public mutating func remove(_ item: SidebarItem) {
        added.remove(item)
        removed.insert(item)
    }

    /// `visible` is every item on screen, in its new order. Hidden items arranged earlier keep their slots.
    public mutating func reorder(_ visible: [SidebarItem]) {
        var next = visible.makeIterator()
        order = all.filter { visible.contains($0) || order.contains($0) }
            .map { visible.contains($0) ? next.next() ?? $0 : $0 }
    }

    public mutating func reset() { self = SidebarLayout() }
}
