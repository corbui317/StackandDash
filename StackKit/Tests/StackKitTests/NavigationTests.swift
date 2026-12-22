import Foundation
import Testing
@testable import StackKit

struct NavigationTests {
    @Test func handAddedAppsWithoutATopologySourceShowNoServersGroup() async {
        let snapshot = await Engine(transport: radarrTransport()).refresh([radarr()], secrets: [:]).snapshot
        #expect(snapshot.board != nil)
        #expect(!SidebarLayout().visible(kinds: [.radarr], hasServers: snapshot.hasServers).contains(.servers))
    }

    @Test func aSourceThatReportsServersShowsTheGroup() async {
        let docker = Instance(name: "nas", kind: .docker, baseURL: URL(string: "http://nas.local:2375")!)
        let t = FakeTransport()
        t.on("/containers/json", json: "[]")
        let snapshot = await Engine(transport: t).refresh([docker], secrets: [:]).snapshot
        #expect(snapshot.hasServers)
    }

    @Test func containersAloneShowTheGroupWhenServersCannotBeListed() async {
        let komodo = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://nas.local:9120")!)
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", status: 500, json: "")
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"web","image":"ghost:5"}]"#)
        let snapshot = await Engine(transport: t).refresh([komodo], secrets: [:]).snapshot
        #expect(snapshot.board?.sections.contains { $0.id == "\(komodo.id)/s" } == true)
        #expect(snapshot.hasServers)
    }

    @Test func aPageOpenedFromACardGoesBack() {
        var navigation = Navigation()
        navigation.open(.downloads)
        #expect(navigation.page == .downloads)
        #expect(navigation.canGoBack)
        #expect(navigation.selection == nil)
        navigation.back()
        #expect(navigation.page == nil)
        #expect(!navigation.canGoBack)
        #expect(navigation.selection == .board)
    }

    @Test func clickingBoardWhileACardPageIsOpenShowsTheBoard() {
        var navigation = Navigation()
        navigation.open(.downloads)
        navigation.select(.board)
        #expect(navigation.page == nil)
        #expect(!navigation.canGoBack)
    }

    @Test func theSelectedItemLeavingTheSidebarShowsTheBoard() {
        var navigation = Navigation()
        navigation.select(.page(.streams))
        navigation.sidebarChanged([.streams])
        #expect(navigation.page == .streams)
        navigation.sidebarChanged([.downloads])
        #expect(navigation.selection == .board)
        #expect(navigation.page == nil)
        navigation.select(.stack("nas/media"))
        navigation.sidebarChanged([.downloads])
        #expect(navigation.selection == .board)
    }

    /// A card can lead to a page that was taken out of the sidebar.
    @Test func aPageOpenedFromACardNeedsNoSidebarItem() {
        var navigation = Navigation()
        navigation.open(.downloads)
        navigation.sidebarChanged([])
        #expect(navigation.page == .downloads)
    }

    @Test func theSameStackClickedTwiceIsScrolledToTwice() {
        var navigation = Navigation()
        for _ in 1...2 {
            navigation.select(.stack("nas/media"))
            #expect(navigation.scrollTarget == "nas/media")
            #expect(navigation.selection == .stack("nas/media"))
            #expect(navigation.page == nil)
            navigation.scrolled()
            #expect(navigation.scrollTarget == nil)
        }
    }

    @Test func cardsLeadToTheirAppsPage() {
        let pages = AppKind.allCases.map { SidebarItem(kind: $0) }
        let expected: [AppKind: SidebarItem] = [
            .radarr: .downloads, .sonarr: .downloads, .prowlarr: .indexers, .komodo: .containers, .portainer: .containers,
            .docker: .containers, .plex: .streams, .seerr: .requests, .tautulli: .history, .glances: .system,
        ]
        #expect(pages == AppKind.allCases.map { expected[$0] })
        #expect(SidebarItem(kind: nil) == nil)
    }
}
