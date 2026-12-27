import Foundation
import Testing
@testable import StackKit

struct WidgetContentTests {
    func snapshot(_ kind: AppKind, _ data: IntegrationData?, error: String? = nil) -> InstanceSnapshot {
        var out = InstanceSnapshot(id: UUID(), name: kind.displayName, kind: kind, status: .ok)
        out.data = data
        out.error = error
        return out
    }
    func containers(_ states: [(String, String)]) -> TopologyData {
        TopologyData(containers: states.map { name, state in
            .init(id: name, source: UUID(), serverID: "s", name: name, image: "x", state: state, status: "", ports: [])
        })
    }

    @Test func radarrAndSonarrShowDownloadsWithProgress() {
        let item = QueueItem(id: 1, title: "Dune", subtitle: "", state: "downloading", progress: 0.42, timeLeft: "00:05:00", warning: false, failed: false)
        for kind in [AppKind.radarr, .sonarr] {
            let widget = snapshot(kind, IntegrationData(arr: ArrData(queue: [item], calendar: [], missing: [], health: ["Disk low"]))).widget
            #expect(widget.figures.map(\.label) == ["Queue", "Health"])
            #expect(widget.activity == "Dune · 42%")
            #expect(widget.rows == [.init(title: "Dune", detail: "00:05:00", progress: 0.42), .init(title: "Disk low")])
        }
    }

    @Test(arguments: [AppKind.komodo, .portainer, .docker]) func containerSourcesShowRunningContainers(kind: AppKind) {
        let widget = snapshot(kind, IntegrationData(topology: containers([("web", "running"), ("db", "exited")]))).widget
        #expect(widget.figures.first?.text == "1 of 2")
        #expect(widget.figures.count == 2)
        #expect(widget.activity == "db is stopped")
        #expect(widget.rows.map(\.title) == ["web"])
    }

    @Test func theBoardsFiguresStayAsTheyWere() {
        let data = IntegrationData(topology: containers([("web", "running")]))
        #expect(snapshot(.docker, data).figures.isEmpty)
        #expect(snapshot(.portainer, data).figures.isEmpty)
        #expect(snapshot(.komodo, data).figures.map(\.label) == ["Running", "Updates"])
    }

    @Test func plexShowsStreamsElseWhatIsNew() {
        let recent = [PlexData.Recent(id: "1", title: "Heat")]
        let stream = PlexData.Stream(id: "s", user: "Ann", title: "Alien", quality: "1080p", progress: 1.4)
        let busy = snapshot(.plex, IntegrationData(plex: PlexData(streams: [stream], libraries: [], recentlyAdded: recent))).widget
        #expect(busy.activity == "Ann is watching Alien")
        #expect(busy.rows == [.init(title: "Alien", detail: "Ann", progress: 1)])
        let idle = snapshot(.plex, IntegrationData(plex: PlexData(streams: [], libraries: [], recentlyAdded: recent))).widget
        #expect(idle.activity == "Nobody is watching")
        #expect(idle.rows.map(\.title) == ["Heat"])
    }

    @Test func seerrListsWaitingFirstAndOnce() {
        func request(_ id: Int, _ title: String, _ state: String) -> MediaRequest {
            MediaRequest(id: id, title: title, requestedBy: "Ann", state: state, media: "movie/\(id)", titleResolved: true)
        }
        let waiting = request(2, "Up", "Pending")
        let widget = snapshot(.seerr, IntegrationData(seerr: SeerrData(pending: [waiting], recent: [waiting, request(1, "Jaws", "Approved")]))).widget
        #expect(widget.activity == "Ann asked for Up")
        #expect(widget.rows.map(\.title) == ["Up", "Jaws"])
    }

    @Test func tautulliShowsTheLastPlay() {
        let play = TautulliData.Play(id: 1, user: "Ann", title: "Alien", date: .now)
        let widget = snapshot(.tautulli, IntegrationData(tautulli: TautulliData(history: [play], totalPlays: 9, totalDuration: "", topUsers: [], topMovies: [], topShows: []))).widget
        #expect(widget.activity == "Ann played Alien")
        #expect(widget.figures.map(\.text) == ["9", "0"])
        #expect(widget.rows == [.init(title: "Alien", detail: "Ann")])
    }

    @Test func prowlarrPutsFailingIndexersFirst() {
        let data = ProwlarrData(indexers: [.init(id: 1, name: "A", state: .healthy), .init(id: 2, name: "B", state: .failing)], health: [])
        let widget = snapshot(.prowlarr, IntegrationData(prowlarr: data)).widget
        #expect(widget.activity == "B is failing")
        #expect(widget.rows.map(\.title) == ["B", "A"])
    }

    @Test func glancesShowsDisks() {
        let data = GlancesData(cpu: 10, memory: 20, disks: [.init(mount: "/mnt", percent: 93)], received: 0, sent: 0, history: [])
        let widget = snapshot(.glances, IntegrationData(glances: data)).widget
        #expect(widget.activity == "/mnt is nearly full")
        #expect(widget.rows == [.init(title: "/mnt", detail: "93%", progress: 0.93)])
    }

    @Test func nothingGoingOnIsSaidPlainly() {
        let widget = snapshot(.radarr, IntegrationData(arr: ArrData(queue: [], calendar: [], missing: [], health: []))).widget
        #expect(widget.activity == "Nothing downloading")
        #expect(widget.rows.isEmpty)
    }

    @Test(arguments: AppKind.allCases) func withNoDataItSaysWhy(kind: AppKind) {
        #expect(snapshot(kind, nil, error: "Unreachable").widget == WidgetContent(activity: "Unreachable"))
        #expect(snapshot(kind, nil).widget == .waiting)
    }
}
