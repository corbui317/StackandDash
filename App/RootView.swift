import StackKit
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case board = "Board"
    case downloads = "Downloads"
    case calendar = "Calendar"
    case libraryHealth = "Missing & Health"
    case containers = "Containers"
    case plex = "Streams"
    case indexers = "Indexers"
    case requests = "Requests"
    case history = "Watch History"
    case system = "System"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .board: "square.grid.2x2"
        case .downloads: "arrow.down.circle"
        case .calendar: "calendar"
        case .libraryHealth: "stethoscope"
        case .containers: "shippingbox"
        case .plex: "play.tv"
        case .indexers: "magnifyingglass"
        case .requests: "tray.and.arrow.down"
        case .history: "clock.arrow.circlepath"
        case .system: "gauge.with.dots.needle.50percent"
        }
    }
}

extension SidebarItem {
    /// The page this item opens; nil for the Servers group.
    var page: Page? {
        switch self {
        case .servers: nil
        case .downloads: .downloads
        case .calendar: .calendar
        case .libraryHealth: .libraryHealth
        case .containers: .containers
        case .streams: .plex
        case .indexers: .indexers
        case .requests: .requests
        case .history: .history
        case .system: .system
        }
    }

    var title: String { page?.rawValue ?? "Servers" }
    var symbol: String { page?.symbol ?? "server.rack" }
}

extension Page {
    var item: SidebarItem? { SidebarItem.allCases.first { $0.page == self } }

    /// Where a card on the board leads.
    init?(kind: AppKind?) {
        switch kind {
        case .radarr, .sonarr: self = .downloads
        case .prowlarr: self = .indexers
        case .komodo, .portainer, .docker: self = .containers
        case .plex: self = .plex
        case .seerr: self = .requests
        case .tautulli: self = .history
        case .glances: self = .system
        case nil: return nil
        }
    }
}

enum Destination: Hashable {
    case server(String), stack(String), page(Page)
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    /// The page on screen, or nil when it is the board.
    private var page: Page? {
        if let d = model.detail { return d }
        if case .page(let p)? = model.destination, p != .board { return p }
        return nil
    }

    var body: some View {
        NavigationSplitView {
            sidebar
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            Group {
                if model.instances.isEmpty {
                    ContentUnavailableView {
                        Label("No services yet", systemImage: "server.rack")
                    } description: {
                        Text("Run setup, or add a service in Settings, to see it here.")
                    } actions: {
                        Button("Run Setup") { openWindow(id: "setup") }.buttonStyle(.glassProminent)
                        SettingsLink { Text("Open Settings") }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.snapshot.unreachableHosts, id: \.self) { HostBanner(host: $0) }
                        ZStack {
                            // Always alive, so its scroll position survives a visit to a page.
                            BoardView().opacity(page == nil ? 1 : 0).allowsHitTesting(page == nil).accessibilityHidden(page != nil)
                            if let page { pageView(page) }
                        }
                    }
                }
            }
            .navigationTitle((page ?? .board).rawValue)
            .toolbar {
                if model.detail != nil {
                    ToolbarItem(placement: .navigation) {
                        Button("Board", systemImage: "chevron.backward") { model.closeDetail() }
                    }
                }
                if page == nil {
                    ToolbarItem {
                        Picker("Show", selection: Binding(get: { model.filter }, set: { model.filter = $0 })) {
                            ForEach(BoardFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } } }
            }
        }
        .frame(minWidth: 760, minHeight: 440)
        .background {
            // A separate view, because two alerts on one view shadow each other.
            Color.clear.alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
        } message: {
            Text(model.actionError ?? "")
        }
        .onAppear { model.windowOpen = true }
        .onDisappear { model.windowOpen = false }
    }

    private var sidebar: some View {
        @Bindable var model = model
        return List(selection: $model.destination) {
            Label(Page.board.rawValue, systemImage: Page.board.symbol).tag(Destination.page(.board))
            // Neighbouring pages share one "Apps" section, wherever the user put the Servers group.
            let groups = sidebarGroups
            ForEach(groups, id: \.self) { group in
                if group == [.servers] {
                    Section("Servers") { servers }
                        .contextMenu { removeButton(.servers) }
                } else {
                    Section(group == groups.first { $0 != [.servers] } ? "Apps" : "") {
                        ForEach(group) { item in
                            if let page = item.page {
                                Label(item.title, systemImage: item.symbol).tag(Destination.page(page))
                                    .contextMenu { removeButton(item) }
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: model.sidebarItems, initial: true) { model.dropHiddenSelection() }
        .onChange(of: model.destination) { _, new in
            // Nil is a card opening its page.
            if new != nil { model.detail = nil }
            switch new {
            case .server(let id), .stack(let id): model.boardTarget = id
            default: break
            }
        }
    }

    private var sidebarGroups: [[SidebarItem]] {
        model.sidebarItems.reduce(into: []) { groups, item in
            if item != .servers, let last = groups.last, last != [.servers] {
                groups[groups.count - 1].append(item)
            } else {
                groups.append([item])
            }
        }
    }

    @ViewBuilder private var servers: some View {
        if let board = model.snapshot.board {
            ForEach(board.sections) { server in
                Label(server.name, systemImage: server.online ? "server.rack" : "exclamationmark.triangle.fill")
                    .tag(Destination.server(server.id))
                    .contextMenu { removeButton(.servers) }
                ForEach(server.stacks) { stack in
                    Label(stack.name, systemImage: "square.stack.3d.up")
                        .padding(.leading, 14)
                        .tag(Destination.stack(stack.id))
                        .contextMenu { removeButton(.servers) }
                }
            }
        } else {
            Text("No servers yet").foregroundStyle(.secondary)
        }
    }

    private func removeButton(_ item: SidebarItem) -> some View {
        Button("Remove from Sidebar") { model.changeSidebar { $0.remove(item) } }
    }

    @ViewBuilder private func pageView(_ page: Page) -> some View {
        switch page {
                        case .board: BoardView()
                        case .downloads: DownloadsView()
                        case .calendar: CalendarView()
                        case .libraryHealth: LibraryHealthView()
                        case .containers: KomodoView()
                        case .plex: PlexView()
                        case .indexers: ProwlarrView()
                        case .requests: RequestsView()
                        case .history: TautulliView()
                        case .system: GlancesView()
        }
    }
}
