import Foundation

/// Where the user is: one value, so the sidebar's selection, a page opened from a card and the board's scroll can't disagree.
public struct Navigation: Equatable, Sendable {
    public enum Place: Hashable, Sendable {
        /// The home page: a widget per instance.
        case instances
        case board
        /// A server or stack, shown on the board.
        case server(String), stack(String)
        /// A page picked in the sidebar.
        case page(SidebarItem)
        /// A page opened from a widget or a card on the board; Back returns there. With an instance, it shows that one only.
        case card(SidebarItem, instance: UUID? = nil, fromBoard: Bool = false)
    }

    private var place = Place.instances
    /// A server or stack the board has yet to scroll to.
    public private(set) var scrollTarget: String?

    public init() {}

    /// The sidebar's selection. None on a page opened from a card, so that clicking Board there is a change the list notices.
    public var selection: Place? {
        if case .card = place { nil } else { place }
    }

    /// The page on screen, or nil when it is Instances or the board.
    public var page: SidebarItem? {
        switch place {
        case .page(let page), .card(let page, _, _): page
        case .instances, .board, .server, .stack: nil
        }
    }

    public var showsInstances: Bool { place == .instances }
    public var showsBoard: Bool { page == nil && !showsInstances }

    /// The one instance the page on screen is about, or nil when it shows all of them.
    public var instance: UUID? {
        if case .card(_, let instance, _) = place { instance } else { nil }
    }

    /// Where Back leads; nil on a page that wasn't opened from a widget or card.
    public var backPlace: Place? {
        if case .card(_, _, let fromBoard) = place { fromBoard ? .board : .instances } else { nil }
    }

    public var canGoBack: Bool { backPlace != nil }

    /// A click or key press in the sidebar. A server or stack is scrolled to each time, also when it was already selected.
    public mutating func select(_ new: Place) {
        place = new
        switch new {
        case .server(let id), .stack(let id): scrollTarget = id
        case .instances, .board, .page, .card: break
        }
    }

    public mutating func open(_ page: SidebarItem, instance: UUID? = nil) {
        place = .card(page, instance: instance, fromBoard: backPlace.map { $0 == .board } ?? !showsInstances)
    }

    public mutating func back() {
        if let backPlace { place = backPlace }
    }

    public mutating func scrolled() { scrollTarget = nil }

    /// Goes back if the instance whose page is open has been deleted.
    public mutating func instancesChanged(_ ids: [UUID]) {
        if let instance, !ids.contains(instance) { back() }
    }

    /// Leaves the selected item if it has left the sidebar: removed, reset, or its app deleted. A server or stack
    /// stays on the board, a page goes home. A page opened from a card stays, as it needs no sidebar item.
    public mutating func sidebarChanged(_ items: [SidebarItem]) {
        switch place {
        case .page(let page) where !items.contains(page): place = .instances
        case .server, .stack: if !items.contains(.servers) { place = .board }
        case .instances, .board, .page, .card: break
        }
    }
}
