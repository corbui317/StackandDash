import Foundation

/// How the first-run setup ended. Absent until the wizard is finished or skipped.
public enum SetupState: String, Codable, Sendable { case finished, skipped }

/// What the user chose about the board. Lives in the shared App Group; holds no secrets.
public struct BoardPrefs: Codable, Equatable, Sendable {
    /// Deck tile id -> id of the card left on top.
    public var topCard: [String: String] = [:]
    /// Tiles the user hid; they show under the Hidden filter.
    public var hiddenTiles: Set<String> = []
    /// Stacks whose infrastructure tiles are shown.
    public var showInfrastructure: Set<String> = []
    /// Server sections and stacks folded shut.
    public var collapsed: Set<String> = []
    /// Suggestions the user turned down.
    public var dismissedSuggestions: Set<String> = []
    /// Fetch app icons from the dashboard-icons CDN. On by default.
    public var downloadIcons = true
    /// Tile id -> name of the icon the user picked for it.
    public var customIcons: [String: String] = [:]
    public var setup: SetupState?
    public var sidebar = SidebarLayout()

    public init() {}

    // Files written before a field existed still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        topCard = try c.decodeIfPresent([String: String].self, forKey: .topCard) ?? [:]
        hiddenTiles = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenTiles) ?? []
        showInfrastructure = try c.decodeIfPresent(Set<String>.self, forKey: .showInfrastructure) ?? []
        collapsed = try c.decodeIfPresent(Set<String>.self, forKey: .collapsed) ?? []
        downloadIcons = try c.decodeIfPresent(Bool.self, forKey: .downloadIcons) ?? true
        customIcons = try c.decodeIfPresent([String: String].self, forKey: .customIcons) ?? [:]
        dismissedSuggestions = try c.decodeIfPresent(Set<String>.self, forKey: .dismissedSuggestions) ?? []
        setup = try c.decodeIfPresent(SetupState.self, forKey: .setup)
        sidebar = try c.decodeIfPresent(SidebarLayout.self, forKey: .sidebar) ?? SidebarLayout()
    }

    /// The wizard opens by itself only on an app that has nothing and has never been set up or skipped.
    public func needsSetup(instances: [Instance]) -> Bool { instances.isEmpty && setup == nil }

    /// Choices adjusted so the board shows `id` (a server or a stack): folds opened, infrastructure shown, hidden tiles brought back.
    /// What jumping to it from the sidebar needs, since the sidebar lists everything.
    public func revealing(_ id: String, in board: Board) -> BoardPrefs {
        var p = self
        guard let section = board.sections.first(where: { $0.id == id || $0.stacks.contains { $0.id == id } }) else { return self }
        p.collapsed.remove(section.id)
        guard let stack = section.stacks.first(where: { $0.id == id }) else { return p }
        p.collapsed.remove(stack.id)
        if board.filtered(p, .all).stack(id: id) == nil { p.showInfrastructure.insert(stack.id) }
        if board.filtered(p, .all).stack(id: id) == nil { p.hiddenTiles.subtract(stack.tiles.map(\.id)) }
        return p
    }

    /// Where the remembered card sits in `cards`; the first card if it is gone.
    public func topIndex(of tile: String, in cards: [Board.Card]) -> Int {
        topCard[tile].flatMap { id in cards.firstIndex { $0.id == id } } ?? 0
    }
}

extension SharedStore {
    public func loadBoardPrefs() -> BoardPrefs {
        (try? JSONDecoder().decode(BoardPrefs.self, from: Data(contentsOf: directory.appendingPathComponent("board.json")))) ?? BoardPrefs()
    }

    public func saveBoardPrefs(_ prefs: BoardPrefs) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(prefs).write(to: directory.appendingPathComponent("board.json"), options: .atomic)
    }
}

public enum BoardFilter: String, CaseIterable, Sendable { case all = "All", problems = "Problems only", hidden = "Hidden" }

extension Board {
    /// What the board shows under the user's choices. Stack counts keep covering everything in the stack.
    public func filtered(_ prefs: BoardPrefs, _ filter: BoardFilter) -> Board {
        var out = self
        out.sections = sections.compactMap { section in
            var section = section
            let had = section.stacks
            // Anything under a machine that is off needs a look, whatever it last reported.
            if filter == .problems, !section.online { return section }
            section.stacks = section.stacks.compactMap { stack in
                var stack = stack
                stack.counted = stack.tiles
                stack.tiles = stack.tiles.filter { tile in
                    switch filter {
                    case .all: !prefs.hiddenTiles.contains(tile.id) && (!tile.isInfrastructure || prefs.showInfrastructure.contains(stack.id))
                    case .problems: tile.health != .green
                    case .hidden: prefs.hiddenTiles.contains(tile.id)
                    }
                }
                return stack.tiles.isEmpty ? nil : stack
            }
            // A server with nothing on it still belongs on the board.
            return section.stacks.isEmpty && !(filter == .all && had.isEmpty) ? nil : section
        }
        return out
    }
}
