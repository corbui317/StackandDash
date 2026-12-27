import Foundation

/// How big a widget is on the Instances page, in grid cells.
public enum WidgetSize: String, Codable, CaseIterable, Sendable {
    case small, medium, large
    public var columns: Int { self == .small ? 1 : 2 }
    public var rows: Int { self == .large ? 2 : 1 }
}

/// The user's choices about the Instances page: order, sizes and what was taken off. An instance it doesn't know
/// shows last, as medium. Methods take the instances there are now: ids it has that aren't among them are left alone,
/// so an unreadable services file, which looks like no instances, can't wipe the layout.
public struct InstanceLayout: Codable, Equatable, Sendable {
    public struct Widget: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID
        public var size = WidgetSize.medium

        init(id: UUID, size: WidgetSize = .medium) {
            self.id = id
            self.size = size
        }

        // A size this version doesn't know still loads.
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(UUID.self, forKey: .id)
            size = try c.decodeIfPresent(String.self, forKey: .size).flatMap(WidgetSize.init) ?? .medium
        }
    }

    private(set) var order: [Widget] = []
    private(set) var removed: Set<UUID> = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        order = try c.decodeIfPresent([Widget].self, forKey: .order) ?? []
        removed = try c.decodeIfPresent(Set<UUID>.self, forKey: .removed) ?? []
    }

    /// What is on the page, in order.
    public func widgets(_ ids: [UUID]) -> [Widget] {
        let here = Set(ids)
        var all = self
        all.store(ids)
        return all.order.filter { here.contains($0.id) }
    }

    /// Instances taken off the page, which can be added back.
    public func offPage(_ ids: [UUID]) -> [UUID] { ids.filter(removed.contains) }

    /// Writes down what is only shown by default, so a change has something to act on.
    private mutating func store(_ ids: [UUID]) {
        let known = Set(order.map(\.id))
        order += ids.filter { !known.contains($0) && !removed.contains($0) }.map { Widget(id: $0) }
    }

    public mutating func resize(_ id: UUID, to size: WidgetSize, in ids: [UUID]) {
        store(ids)
        if let i = order.firstIndex(where: { $0.id == id }) { order[i].size = size }
    }

    public mutating func remove(_ id: UUID) {
        order.removeAll { $0.id == id }
        removed.insert(id)
    }

    public mutating func addBack(_ id: UUID, in ids: [UUID]) {
        guard removed.contains(id) else { return }
        store(ids)
        removed.remove(id)
        order.append(Widget(id: id))
    }

    /// Puts `id` just before `target`, or last when there is none.
    public mutating func move(_ id: UUID, before target: UUID?, in ids: [UUID]) {
        store(ids)
        guard id != target, let i = order.firstIndex(where: { $0.id == id }) else { return }
        let widget = order.remove(at: i)
        order.insert(widget, at: target.flatMap { t in order.firstIndex { $0.id == t } } ?? order.endIndex)
    }

    /// Puts `id` in `target`'s place, pushing it towards where `id` came from. What dropping one widget on another does.
    public mutating func move(_ id: UUID, onto target: UUID, in ids: [UUID]) {
        let shown = widgets(ids).map(\.id)
        guard let from = shown.firstIndex(of: id), let to = shown.firstIndex(of: target), from != to else { return }
        move(id, before: from > to ? target : shown.dropFirst(to + 1).first, in: ids)
    }

    /// One place earlier (-1) or later (1) among the widgets on the page.
    public mutating func step(_ id: UUID, by step: Int, in ids: [UUID]) {
        let shown = widgets(ids).map(\.id)
        guard let i = shown.firstIndex(of: id), shown.indices.contains(i + step) else { return }
        move(id, onto: shown[i + step], in: ids)
    }

    /// The instance no longer exists.
    public mutating func delete(_ id: UUID) {
        order.removeAll { $0.id == id }
        removed.remove(id)
    }
}

/// Where widgets sit: cells of a grid that is as wide as the page.
public enum WidgetGrid {
    public struct Cell: Equatable, Sendable {
        public var column: Int
        public var row: Int
        public var size: WidgetSize
    }

    /// An even number of columns of at least `cell` points, so medium and large widgets, two wide, reach the right edge.
    /// Two until four fit, then four, six and so on. Two is the least, however narrow. They then stretch to both edges.
    public static func columns(width: Double, cell: Double = 150, gap: Double = 14) -> Int {
        guard width.isFinite else { return 2 }
        let fit = Int((width + gap) / (cell + gap))
        return max(2, fit - fit % 2)
    }

    /// Rows are as tall as a column is wide, up to a limit, so wide columns don't make one widget fill the window.
    public static func rowHeight(column: Double) -> Double { min(column, 170) }

    /// Each widget takes the first place it fits, row by row, in order, so later small ones close up gaps.
    public static func pack(_ sizes: [WidgetSize], columns: Int) -> [Cell] {
        let columns = max(2, columns)
        var taken: Set<Int> = []
        return sizes.map { size -> Cell in
            var row = 0
            while true {
                for column in 0...(columns - size.columns) {
                    let cells = (0..<size.rows).flatMap { r in (0..<size.columns).map { (row + r) * columns + column + $0 } }
                    if taken.isDisjoint(with: cells) {
                        taken.formUnion(cells)
                        return Cell(column: column, row: row, size: size)
                    }
                }
                row += 1
            }
        }
    }
}
