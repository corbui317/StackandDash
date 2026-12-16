import Foundation
import Testing
@testable import StackKit

struct SeerrTests {
    let i = Instance(name: "Requests", kind: .seerr, baseURL: URL(string: "http://nas.local:5055")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("take=20", fixture: "seerr-recent.json")
        t.on("filter=pending", fixture: "seerr-pending.json")
        t.on("/api/v1/movie/45745", json: #"{"title":"Sintel"}"#)
        t.on("/api/v1/tv/999", json: #"{"name":"Pioneer One"}"#)
        return t
    }()

    @Test func pendingAndRecentRequests() async {
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0].data?.seerr
        #expect(s?.pending.map(\.title) == ["Sintel"])
        #expect(s?.pending.map(\.requestedBy) == ["alex"])
        #expect(s?.recent.map(\.title) == ["Sintel", "Pioneer One"])
        #expect(s?.recent.map(\.state) == ["Pending", "Approved"])
    }

    @Test func titlesAreLookedUpOnce() async {
        let engine = Engine(transport: t)
        _ = await engine.refresh([i], secrets: [:])
        _ = await engine.refresh([i], secrets: [:])
        #expect(t.requests.filter { $0.url!.path == "/api/v1/movie/45745" }.count == 1)
    }

    @Test func missingTitleFallsBack() async {
        t.on("/api/v1/movie/45745", status: 500, json: "")
        let s = await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0]
        #expect(s.status == .ok)
        #expect(s.data?.seerr?.pending.map(\.title) == ["Movie 45745"])
    }

    @Test func authFailure() async {
        t.on("http", status: 403, json: "{}")
        #expect(await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0].status == .authFailed)
    }

    @Test(arguments: [(Action.approveRequest(id: 31), "/api/v1/request/31/approve"), (.declineRequest(id: 31), "/api/v1/request/31/decline")])
    func approveAndDecline(action: Action, path: String) async {
        t.on(path, json: "{}")
        #expect(await Engine(transport: t).perform(action, on: i, secret: "k") == .success)
        #expect(t.requests.map(\.url?.path) == [path])
        #expect(t.requests[0].httpMethod == "POST")
    }

    @Test func readOnlyRefuses() async {
        var ro = i
        ro.readOnly = true
        _ = await Engine(transport: t).perform(.approveRequest(id: 31), on: ro, secret: "k")
        #expect(t.requests.isEmpty)
    }
}
