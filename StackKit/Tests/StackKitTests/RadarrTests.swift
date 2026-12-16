import Foundation
import Testing
@testable import StackKit

struct RadarrTests {
    @Test func queueAppearsInSnapshot() async {
        let t = radarrTransport()
        let i = radarr()
        let snap = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot
        let s = snap.instances[0]
        #expect(s.status == .ok)
        #expect(s.data?.arr?.queue.map(\.title) == ["Sintel", "Tears of Steel"])
        #expect(s.data?.arr?.queue[0].progress == 0.75)
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-Api-Key") == "k" })
    }

    @Test func authFailure() async {
        let t = FakeTransport()
        t.on("/api/v3", status: 401, json: "{}")
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "bad"]).snapshot.instances[0]
        #expect(s.status == .authFailed)
        #expect(s.error?.contains("401") == true)
    }

    @Test func unreachable() async {
        let t = FakeTransport()
        t.fail(.cannotConnectToHost)
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.error != nil)
    }

    @Test func malformed() async {
        let t = radarrTransport()
        t.on("/api/v3/queue", json: "<html>nope</html>")
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.error?.contains("Unexpected response") == true)
    }

    @Test func testConnection() async {
        let i = radarr()
        #expect(await Engine(transport: radarrTransport()).test(i, secret: "k") == .success)
        let t = FakeTransport()
        t.on("/api/v3/system/status", status: 401, json: "{}")
        guard case .failure(let message) = await Engine(transport: t).test(i, secret: "bad") else { Issue.record("expected failure"); return }
        #expect(message.contains("401"))
    }
}
