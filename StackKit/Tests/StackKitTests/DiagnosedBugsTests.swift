import Foundation
import Testing
@testable import StackKit

/// Reproductions of reported bugs, kept red with `withKnownIssue` until each is fixed.
/// When a fix lands, its known issue stops failing and Swift Testing flags it: drop the wrapper then.
struct DiagnosedBugsTests {
    let docker = Instance(name: "Docker host", kind: .docker, baseURL: URL(string: "http://192.168.1.20:2375")!)
    let portainer = Instance(name: "Portainer", kind: .portainer, baseURL: URL(string: "https://192.168.1.20:9443")!)

    /// Refreshes once with the source answering, then twice with it unreachable, so it counts as down.
    func downAfterSuccess(_ instance: Instance, _ t: FakeTransport) async -> Snapshot {
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([instance], secrets: [instance.id: "k"])
        t.fail(.cannotConnectToHost)
        clock.date += 10
        _ = await engine.refresh([instance], secrets: [instance.id: "k"])
        clock.date += 10
        return await engine.refresh([instance], secrets: [instance.id: "k"]).snapshot
    }

    // Issue 3: a down topology source keeps showing its last data as live.
    @Test func downTopologySourceStillShowsServersOnlineAndAllIsWell() async {
        let t = FakeTransport()
        t.on("/containers/json", json: #"[{"Image":"ghost:5","Names":["/blog"],"State":"running","Status":"Up"}]"#)
        let snap = await downAfterSuccess(docker, t)
        #expect(snap.instances[0].isDown)
        withKnownIssue("Topology from a down source is shown as current") {
            #expect(snap.topology?.servers.allSatisfy { !$0.online } ?? true)
            #expect(snap.board?.filtered(BoardPrefs(), .problems).sections.isEmpty == false)
        }
    }

    // Issue 4: one Portainer environment that fails drops every environment.
    @Test func oneUnreadablePortainerEnvironmentDropsTheWholeSource() async {
        let t = FakeTransport()
        t.on("/api/endpoints", fixture: "portainer-endpoints.json")
        t.on("/api/endpoints/1/docker/containers/json", json: #"[{"Image":"ghost:5","Names":["/blog"],"State":"running","Status":"Up"}]"#)
        t.on("/api/endpoints/2/docker/containers/json", status: 502, json: "")
        let snap = await Engine(transport: t).refresh([portainer], secrets: [portainer.id: "ptr"]).snapshot
        withKnownIssue("A failing environment throws out of Portainer.fetch") {
            #expect(snap.instances[0].status == .ok)
            #expect(snap.topology?.containers.map(\.name) == ["blog"])
        }
    }

    // Issue 5: the menu bar shows Problems instead of Down, and Problems never names a down source.
    @Test func downPortainerVanishesFromTheMenuBarWhenAContainerIsStopped() async {
        let t = FakeTransport()
        t.on("/api/endpoints", json: #"[{"Id":1,"Name":"local","URL":"unix:///var/run/docker.sock","Status":1}]"#)
        t.on("/api/endpoints/1/docker/containers/json", json: #"[{"Image":"ghost:5","Names":["/blog"],"State":"exited","Status":"Exited (0)"}]"#)
        let snap = await downAfterSuccess(portainer, t)
        #expect(snap.instances[0].isDown)
        // Mirrors MenuBarView: the Problems list replaces the Down list whenever it is not empty.
        let problems = snap.board?.problems ?? []
        let lines = !problems.isEmpty ? problems.prefix(8).map(\.line) : snap.instances.filter(\.isDown).map(\.name)
        #expect(lines == ["local > Ungrouped: blog is stopped"])
        withKnownIssue("Board.problems leaves out down topology sources") {
            #expect(lines.contains { $0.contains("Portainer") })
        }
    }

    // Issue 6: the Problems filter and the menu bar's problem list disagree on an unwell app.
    @Test func problemsFilterMissesAnAppThatNeedsAttention() async {
        let t = radarrTransport()
        t.on("/api/v3/", status: 401, json: "")
        let board = await Engine(transport: t).refresh([radarr()], secrets: [:]).snapshot.board!
        #expect(board.problems.map(\.state) == ["needs attention"])
        withKnownIssue("filtered(.problems) only looks at isRunning and isDown") {
            #expect(board.filtered(BoardPrefs(), .problems).sections.isEmpty == false)
        }
    }

    // Issue 7 (logic part): a stack picked in the sidebar is not always on the board to scroll to.
    @Test func sidebarStacksAreNotAlwaysScrollTargets() async {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: """
        [{"server_id":"s","name":"blog","image":"ghost:5","state":"running","labels":{"com.docker.compose.project":"edge"}},
         {"server_id":"s","name":"watchtower","image":"containrrr/watchtower","state":"running"}]
        """)
        let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
        let board = await Engine(transport: t).refresh([core], secrets: [:]).snapshot.board!
        // Mirrors RootView's sidebar (unfiltered board) and BoardView's ids (filtered board, stacks only when the section is open).
        let sidebar = board.stacks.map(\.stack.id).filter { !$0.hasPrefix("other/") }
        func targets(_ prefs: BoardPrefs) -> Set<String> {
            Set(board.filtered(prefs, .all).sections.flatMap { s in [s.id] + (prefs.collapsed.contains(s.id) ? [] : s.stacks.map(\.id)) })
        }
        #expect(sidebar.map { $0.split(separator: "/").suffix(2).joined(separator: "/") }.sorted() == ["s/Ungrouped", "s/edge"])
        withKnownIssue("A stack of only infrastructure is filtered off the board") {
            #expect(Set(sidebar).isSubset(of: targets(BoardPrefs())))
        }
        var collapsed = BoardPrefs()
        let server = board.sections.first { $0.name == "box" }!.id
        collapsed.collapsed = [server]
        collapsed.showInfrastructure = Set(sidebar)
        withKnownIssue("Stacks in a collapsed section have no id on the board") {
            #expect(Set(sidebar).isSubset(of: targets(collapsed)))
        }
    }

    // Issue 9: icon downloads send private image names to the CDN.
    @Test func privateImageNameIsSentToTheIconCDN() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let t = FakeTransport()
        let store = IconStore(directory: dir, transport: t)
        let slug = try #require(IconName.slug(kind: nil, image: "registry.internal.example/acme/secret-tool:1.2", name: "secret-tool"))
        _ = await store.icon(slug: slug, download: BoardPrefs().downloadIcons)
        let sent = t.requests.compactMap(\.url?.absoluteString)
        #expect(sent == ["https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/secret-tool.png"])
        withKnownIssue("Any container image name is looked up on the CDN") {
            #expect(sent.isEmpty)
        }
    }
}
