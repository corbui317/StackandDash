import Foundation

/// Where the user is: one value, so the sidebar's selection, a page opened from a card and the board's scroll can't disagree.
public struct Navigation: Equatable, Sendable {
    public enum Place: Hashable, Sendable {
        case board
        /// A server or stack, shown on the board.
        case server(String), stack(String)
        /// A page picked in the sidebar.
        case page(SidebarItem)
        /// A page opened from a card on the board; Back returns there. With an instance, it shows that one only.
        case card(SidebarItem, instance: UUID? = nil)
    }

    private var place = Place.board
    /// A server or stack the board has yet to scroll to.
    public private(set) var scrollTarget: String?

    public init() {}

    /// The sidebar's selection. None on a page opened from a card, so that clicking Board there is a change the list notices.
    public var selection: Place? {
        if case .card = place { nil } else { place }
    }

    /// The page on screen, or nil when it is the board.
    public var page: SidebarItem? {
        switch place {
        case .page(let page), .card(let page, _): page
        case .board, .server, .stack: nil
        }
    }

    /// The one instance the page on screen is about, or nil when it shows all of them.
    public var instance: UUID? {
        if case .card(_, let instance) = place { instance } else { nil }
    }

    public var canGoBack: Bool {
        if case .card = place { true } else { false }
    }

    /// A click or key press in the sidebar. A server or stack is scrolled to each time, also when it was already selected.
    public mutating func select(_ new: Place) {
        place = new
        switch new {
        case .server(let id), .stack(let id): scrollTarget = id
        case .board, .page, .card: break
        }
    }

    public mutating func open(_ page: SidebarItem, instance: UUID? = nil) { place = .card(page, instance: instance) }

    public mutating func back() { place = .board }

    public mutating func scrolled() { scrollTarget = nil }

    /// Goes back to the board if the instance whose page is open has been deleted.
    public mutating func instancesChanged(_ ids: [UUID]) {
        if let instance, !ids.contains(instance) { place = .board }
    }

    /// Goes back to the board if the selected item has left the sidebar: removed, reset, or its app deleted.
    /// A page opened from a card stays, as it needs no sidebar item.
    public mutating func sidebarChanged(_ items: [SidebarItem]) {
        let item: SidebarItem? = switch place {
        case .page(let page): page
        case .server, .stack: .servers
        case .board, .card: nil
        }
        if let item, !items.contains(item) { place = .board }
    }
}
