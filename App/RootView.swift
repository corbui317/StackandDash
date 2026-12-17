import StackKit
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case downloads = "Downloads"
    case calendar = "Calendar"
    case libraryHealth = "Missing & Health"
    case containers = "Containers"
    case plex = "Plex"
    case indexers = "Indexers"
    case requests = "Requests"
    case history = "Watch History"
    case system = "System"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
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

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var page: Page? = .overview

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(page.rawValue, systemImage: page.symbol)
                    .tag(page)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            Group {
                if model.instances.isEmpty {
                    ContentUnavailableView {
                        Label("No services yet", systemImage: "server.rack")
                    } description: {
                        Text("Add a service in Settings to see it here.")
                    } actions: {
                        SettingsLink { Text("Open Settings") }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.snapshot.unreachableHosts, id: \.self) { HostBanner(host: $0) }
                        switch page ?? .overview {
                        case .overview: OverviewView { self.page = $0 }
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
            }
            .navigationTitle((page ?? .overview).rawValue)
            .toolbar {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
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
}
