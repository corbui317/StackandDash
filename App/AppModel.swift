import StackKit
import SwiftUI
import WidgetKit

@MainActor @Observable
final class AppModel {
    private(set) var instances: [Instance] = []
    private(set) var snapshot: Snapshot
    var errorMessage: String?
    private(set) var boardPrefs = BoardPrefs()
    /// The page a card opened over the board; the board stays underneath so Back returns to the same spot.
    var detail: Page?
    /// What the board shows; chosen in the toolbar.
    var filter = BoardFilter.all
    /// A server or stack the board should scroll to.
    var boardTarget: String?
    var actionError: String?
    /// The sidebar's selection.
    var destination: Destination? = .page(.board)
    var windowOpen = false {
        didSet { if windowOpen != oldValue { startPolling() } }
    }
    private var polling: Task<Void, Never>?
    private var lastPoll: Date?
    /// Set when instances.json is unreadable and could not be moved aside.
    private var savingBlocked = false
    private var widgetReload: (date: Date, health: Health)?
    /// Decided once at launch: whether the setup wizard opens instead of the main window.
    private(set) var launchesIntoSetup = false

    private let store = SharedStore.standard()
    private let secrets: any SecretStore
    private let engine: Engine
    let icons: IconStore

    init() {
        secrets = KeychainStore(accessGroup: SharedStore.teamScoped(Bundle.main.object(forInfoDictionaryKey: "KeychainGroup") as? String))
        let saved = store.loadSnapshot()
        snapshot = saved
        let transport = URLSessionTransport()
        engine = Engine(transport: transport, snapshot: saved)
        icons = IconStore(directory: store.directory, transport: transport)
        do {
            instances = try store.loadInstances()
        } catch {
            do {
                let backup = try store.setAsideInstances()
                errorMessage = "StacknDash could not read your saved services, so it kept the file as \(backup.path) and started with an empty list. Nothing was deleted."
            } catch let moveError {
                savingBlocked = true
                errorMessage = "StacknDash could not read your saved services or back up the file (\(moveError.localizedDescription)). Changes are turned off so the file isn't overwritten."
            }
        }
        boardPrefs = store.loadBoardPrefs()
        // Not when the saved services couldn't be read: the main window has to say so.
        launchesIntoSetup = errorMessage == nil && boardPrefs.needsSetup(instances: instances)
        startPolling()
    }

    /// Supported apps seen on a server that aren't set up yet. Never added without the user's say.
    var suggestions: [Suggestion] { snapshot.suggestions(dismissed: boardPrefs.dismissedSuggestions) }

    func dismiss(_ suggestion: Suggestion) { toggle(\.dismissedSuggestions, suggestion.id) }

    /// Finishing always records; skipping never overwrites an earlier result.
    func endSetup(_ state: SetupState) {
        // Otherwise reopening the app from the Dock in this same session could bring the wizard back.
        launchesIntoSetup = false
        guard state == .finished || boardPrefs.setup == nil else { return }
        boardPrefs.setup = state
        if state == .finished {
            detail = nil
            destination = .page(.board)
        }
        try? store.saveBoardPrefs(boardPrefs)
    }

    /// Opens a page from a board card. The sidebar selects nothing, so that clicking Board there is a change it notices.
    func open(_ page: Page) {
        detail = page
        destination = nil
    }

    func closeDetail() {
        detail = nil
        destination = .page(.board)
    }

    /// Goes back to the board if the selected item has left the sidebar: removed, reset, or its app deleted.
    func dropHiddenSelection() {
        let item: SidebarItem? = switch destination {
        case .page(let page): page.item
        case .server, .stack: .servers
        case nil: nil
        }
        if let item, !sidebarItems.contains(item) { destination = .page(.board) }
    }

    var sidebarItems: [SidebarItem] {
        boardPrefs.sidebar.visible(kinds: Set(instances.map(\.kind)), hasServers: snapshot.board != nil)
    }

    var hiddenSidebarItems: [SidebarItem] {
        boardPrefs.sidebar.hidden(kinds: Set(instances.map(\.kind)), hasServers: snapshot.board != nil)
    }

    func changeSidebar(_ change: (inout SidebarLayout) -> Void) {
        change(&boardPrefs.sidebar)
        try? store.saveBoardPrefs(boardPrefs)
    }

    func setDownloadIcons(_ on: Bool) {
        boardPrefs.downloadIcons = on
        try? store.saveBoardPrefs(boardPrefs)
    }

    func setCustomIcon(_ data: Data, for tile: String) {
        do {
            boardPrefs.customIcons[tile] = try icons.saveCustom(data, for: tile)
            try store.saveBoardPrefs(boardPrefs)
        } catch { actionError = "Could not save that icon: \(error.localizedDescription)" }
    }

    func clearCustomIcon(for tile: String) {
        boardPrefs.customIcons[tile] = nil
        try? store.saveBoardPrefs(boardPrefs)
    }

    /// Makes a server or stack from the sidebar show up on the board, whatever was folded or filtered away.
    func reveal(_ id: String) {
        guard let board = snapshot.board else { return }
        filter = .all
        boardPrefs = boardPrefs.revealing(id, in: board)
        try? store.saveBoardPrefs(boardPrefs)
    }

    func toggle(_ set: WritableKeyPath<BoardPrefs, Set<String>>, _ id: String) {
        if boardPrefs[keyPath: set].remove(id) == nil { boardPrefs[keyPath: set].insert(id) }
        try? store.saveBoardPrefs(boardPrefs)
    }

    func setTopCard(_ card: String, on tile: String) {
        boardPrefs.topCard[tile] = card
        try? store.saveBoardPrefs(boardPrefs)
    }

    /// Every 10 s while the window is open, every 60 s otherwise.
    func startPolling() {
        polling?.cancel()
        let interval: Duration = windowOpen ? .seconds(10) : .seconds(60)
        // A restarted loop waits out the rest of the interval: two checks back to back would call a service down at once.
        let wait = lastPoll.map { max(0, Double(interval.components.seconds) + $0.timeIntervalSinceNow) } ?? 0
        polling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            while !Task.isCancelled {
                // The refresh itself is not tied to the loop, so restarting the loop never records a cancelled check as a failure.
                self?.lastPoll = Date()
                await Task { await self?.refresh() }.value
                try? await Task.sleep(for: interval)
            }
        }
    }

    func refresh() async {
        let current = instances
        var keys: [UUID: String] = [:]
        for instance in current {
            keys[instance.id] = try? secrets.secret(for: instance.id)
        }
        let result = await engine.refresh(current, secrets: keys, interval: windowOpen ? 10 : 60)
        snapshot = result.snapshot
        try? store.saveSnapshot(snapshot)
        await Notifier.post(result.alerts)
        // At most one reload a minute for changing numbers; a health change goes out at once.
        if widgetReload.map({ snapshot.date.timeIntervalSince($0.date) >= 55 || snapshot.health != $0.health }) ?? true {
            widgetReload = (snapshot.date, snapshot.health)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func perform(_ action: Action, on id: UUID) {
        guard let instance = instances.first(where: { $0.id == id }) else { return }
        let key = secret(for: instance)
        Task {
            if case .failure(let message) = await engine.perform(action, on: instance, secret: key) {
                actionError = message
            }
            await refresh()
        }
    }

    func isReadOnly(_ id: UUID) -> Bool {
        instances.first { $0.id == id }?.readOnly ?? true
    }

    func secret(for instance: Instance) -> String {
        (try? secrets.secret(for: instance.id)) ?? ""
    }

    func test(_ instance: Instance, secret: String) async -> TestResult {
        await engine.test(instance, secret: secret)
    }

    func detect(_ source: DetectSource, at url: URL, secret: String, certPin: String?) async -> DetectResult {
        await engine.detect(source, at: url, secret: secret, certPin: certPin)
    }

    /// Reads the file picked for "Import from Homepage"; sets `errorMessage` if it can't.
    func readHomepage(_ picked: Result<URL, any Error>) -> HomepageImport.Result? {
        do {
            let url = try picked.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try HomepageImport.parse(String(contentsOf: url, encoding: .utf8))
        } catch {
            errorMessage = "Could not import that file: \(error.localizedDescription)"
            return nil
        }
    }

    /// Returns false (and sets `errorMessage`) if nothing could be saved.
    @discardableResult
    func save(_ instance: Instance, secret: String) -> Bool {
        guard !savingBlocked else {
            errorMessage = "Your saved services could not be read, so changes are turned off to protect the file."
            return false
        }
        var updated = instances
        if let i = updated.firstIndex(where: { $0.id == instance.id }) { updated[i] = instance } else { updated.append(instance) }
        do {
            try secrets.setSecret(secret, for: instance.id)
            try store.saveInstances(updated)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        instances = updated
        Task { await refresh() }
        return true
    }

    func delete(_ instance: Instance) {
        guard !savingBlocked else { return }
        let updated = instances.filter { $0.id != instance.id }
        do {
            try store.saveInstances(updated)
            try secrets.deleteSecret(for: instance.id)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        instances = updated
        Task { await refresh() }
    }
}
