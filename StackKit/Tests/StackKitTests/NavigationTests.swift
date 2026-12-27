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

    @Test func instancesIsTheStartingPlace() {
        let navigation = Navigation()
        #expect(navigation.selection == .instances)
        #expect(navigation.showsInstances)
        #expect(!navigation.showsBoard)
        #expect(navigation.page == nil)
    }

    @Test func aPageOpenedFromAWidgetGoesBackToInstances() {
        var navigation = Navigation()
        navigation.open(.downloads, instance: UUID())
        #expect(navigation.backPlace == .instances)
        #expect(!navigation.showsInstances && !navigation.showsBoard)
        navigation.back()
        #expect(navigation.selection == .instances)
        #expect(!navigation.canGoBack)
    }

    @Test func aPageOpenedFromACardGoesBack() {
        var navigation = Navigation()
        navigation.select(.board)
        navigation.open(.downloads)
        #expect(navigation.backPlace == .board)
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
        #expect(navigation.selection == .instances)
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

    @Test func anInstancesCardOpensItsPageAndGoesBack() async {
        let instance = radarr()
        let snapshot = await Engine(transport: radarrTransport()).refresh([instance], secrets: [:]).snapshot
        let card = snapshot.board!.sections[0].stacks[0].tiles[0].deck[0]
        #expect(card.instance == instance.id)
        var navigation = Navigation()
        navigation.select(.board)
        navigation.open(.downloads, instance: card.instance)
        #expect(navigation.page == .downloads)
        #expect(navigation.instance == instance.id)
        #expect(navigation.selection == nil)
        navigation.back()
        #expect(navigation.page == nil)
        #expect(navigation.instance == nil)
    }

    @Test func theAllCardOpensTheAppsPage() {
        let all = Board.Card.all([.stub("a"), .stub("b")])
        #expect(all.instance == nil)
        var navigation = Navigation()
        navigation.open(.downloads, instance: all.instance)
        #expect(navigation.page == .downloads)
        #expect(navigation.instance == nil)
        navigation.instancesChanged([])
        #expect(navigation.page == .downloads)
    }

    @Test func aDeletedInstancesPageCloses() {
        let id = UUID()
        var navigation = Navigation()
        navigation.open(.streams, instance: id)
        navigation.instancesChanged([id, UUID()])
        #expect(navigation.instance == id)
        navigation.instancesChanged([UUID()])
        #expect(navigation.page == nil)
        #expect(navigation.selection == .instances)
        navigation.select(.board)
        navigation.open(.streams, instance: id)
        navigation.instancesChanged([])
        #expect(navigation.selection == .board)
    }

    @Test func aSidebarClickLeavesAnInstancesPage() {
        var navigation = Navigation()
        navigation.open(.downloads, instance: UUID())
        navigation.select(.page(.downloads))
        #expect(navigation.page == .downloads)
        #expect(navigation.instance == nil)
        #expect(!navigation.canGoBack)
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
