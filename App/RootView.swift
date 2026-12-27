import StackKit
import SwiftUI

extension SidebarItem {
    var title: String {
        switch self {
        case .servers: "Servers"
        case .downloads: "Downloads"
        case .calendar: "Calendar"
        case .libraryHealth: "Missing & Health"
        case .containers: "Containers"
        case .streams: "Streams"
        case .indexers: "Indexers"
        case .requests: "Requests"
        case .history: "Watch History"
        case .system: "System"
        }
    }

    var symbol: String {
        switch self {
        case .servers: "server.rack"
        case .downloads: "arrow.down.circle"
        case .calendar: "calendar"
        case .libraryHealth: "stethoscope"
        case .containers: "shippingbox"
        case .streams: "play.tv"
        case .indexers: "magnifyingglass"
        case .requests: "tray.and.arrow.down"
        case .history: "clock.arrow.circlepath"
        case .system: "gauge.with.dots.needle.50percent"
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    @AppStorage("sidebarHidden") private var sidebarHidden = false

    @State private var adding: AddStep?

    private var page: SidebarItem? { model.navigation.page }

    var body: some View {
        // The split view brings its own toggle button; only its state is kept here.
        NavigationSplitView(columnVisibility: Binding(get: { sidebarHidden ? .detailOnly : .all }, set: { sidebarHidden = $0 == .detailOnly })) {
            sidebar
            // Capped, so that two widget columns always have room for their text.
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 280)
        } detail: {
            Group {
                if model.instances.isEmpty {
                    ContentUnavailableView {
                        Label("No services yet", systemImage: "server.rack")
                    } description: {
                        Text("Run setup, or add a service with + or in Settings, to see it here.")
                    } actions: {
                        Button("Run Setup") { openWindow(id: "setup") }.buttonStyle(.glassProminent)
                        SettingsLink { Text("Open Settings") }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.snapshot.unreachableHosts, id: \.self) { HostBanner(host: $0) }
                        ZStack {
                            // Always alive, so its scroll position survives a visit to a page.
                            let board = model.navigation.showsBoard
                            BoardView().opacity(board ? 1 : 0).allowsHitTesting(board).accessibilityHidden(!board)
                            // Kept alive like the board, for the same reason.
                            let home = model.navigation.showsInstances
                            InstancesView().opacity(home ? 1 : 0).allowsHitTesting(home).accessibilityHidden(!home)
                            if let page { pageView(page) }
                        }
                    }
                }
            }
            // One background for every state and page here; the pages above it are see-through.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PageBackground() }
            .navigationTitle(model.instances.first { $0.id == model.navigation.instance }?.name ?? page?.title ?? (model.navigation.showsInstances ? "Instances" : "Board"))
            .toolbar {
                if let back = model.navigation.backPlace {
                    ToolbarItem(placement: .navigation) {
                        Button(back == .board ? "Board" : "Instances", systemImage: "chevron.backward") { model.navigation.back() }
                    }
                }
                if model.navigation.showsBoard {
                    ToolbarItem {
                        Picker("Show", selection: Binding(get: { model.filter }, set: { model.filter = $0 })) {
                            ForEach(BoardFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                if model.navigation.showsInstances {
                    ToolbarItem { Button("Add", systemImage: "plus") { adding = .panel }.help("Add to the page") }
                }
                ToolbarItem {
                    let dark = model.boardPrefs.theme == .dark
                    Button(dark ? "Switch to Light" : "Switch to Dark", systemImage: dark ? "sun.max" : "moon") { model.setTheme(dark ? .light : .dark) }
                        .help(dark ? "Switch to Light" : "Switch to Dark")
                }
                ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } } }
            }
            .modifier(AddSheets(step: $adding))
        }
        .frame(minWidth: 760, minHeight: 440)
        .onChange(of: model.instances.map(\.id), initial: true) { _, ids in model.navigation.instancesChanged(ids) }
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
        // Keyboard selection and clicks on another row come through here; `jumpRow` also covers a click on the selected one.
        let selection = Binding(get: { model.navigation.selection }, set: { if let place = $0 { model.navigation.select(place) } })
        return List(selection: selection) {
            Label("Instances", systemImage: "rectangle.3.group").tag(Navigation.Place.instances)
            Label("Board", systemImage: "square.grid.2x2").tag(Navigation.Place.board)
            // Neighbouring pages share one "Apps" section, wherever the user put the Servers group.
            let groups = sidebarGroups
            ForEach(groups, id: \.self) { group in
                if group == [.servers] {
                    Section("Servers") { servers }
                        .contextMenu { removeButton(.servers) }
                } else {
                    Section(group == groups.first { $0 != [.servers] } ? "Apps" : "") {
                        ForEach(group) { item in
                            Label(item.title, systemImage: item.symbol).tag(Navigation.Place.page(item))
                                .contextMenu { removeButton(item) }
                        }
                    }
                }
            }
        }
        .onChange(of: model.sidebarItems, initial: true) { model.navigation.sidebarChanged(model.sidebarItems) }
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
                jumpRow(Label(server.name, systemImage: server.online ? "server.rack" : "exclamationmark.triangle.fill"), to: .server(server.id))
                    .contextMenu { removeButton(.servers) }
                ForEach(server.stacks) { stack in
                    jumpRow(Label(stack.name, systemImage: "square.stack.3d.up").padding(.leading, 14), to: .stack(stack.id))
                        .contextMenu { removeButton(.servers) }
                }
            }
        } else {
            Text("No servers yet").foregroundStyle(.secondary)
        }
    }

    /// A server or stack row. A List reports no change when the selected row is clicked again, so the click is also read
    /// directly, across the row's whole width.
    private func jumpRow(_ row: some View, to place: Navigation.Place) -> some View {
        row.frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .simultaneousGesture(TapGesture().onEnded { model.navigation.select(place) })
            .tag(place)
    }

    private func removeButton(_ item: SidebarItem) -> some View {
        Button("Remove from Sidebar") { model.changeSidebar { $0.remove(item) } }
    }

    @ViewBuilder private func pageView(_ page: SidebarItem) -> some View {
        switch page {
        case .servers: EmptyView() // A group in the sidebar, never a page.
        case .downloads: if let id = model.navigation.instance { ArrInstanceView().id(id) } else { DownloadsView() }
        case .calendar: CalendarView()
        case .libraryHealth: LibraryHealthView()
        case .containers: ContainersView()
        case .streams: PlexView()
        case .indexers: ProwlarrView()
        case .requests: RequestsView()
        case .history: TautulliView()
        case .system: GlancesView()
        }
    }
}
