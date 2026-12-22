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
}
