import Foundation
import Testing
@testable import StackKit

struct GlancesTests {
    let i = Instance(name: "NAS", kind: .glances, baseURL: URL(string: "http://nas.local:61208")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        for part in ["cpu", "mem", "fs", "network"] { t.on("/api/4/\(part)", fixture: "glances-\(part).json") }
        return t
    }()
    let clock = Clock()
    var engine: Engine { Engine(transport: t, now: { [clock] in clock.date }) }

    @Test func currentLoad() async {
        let d = await engine.refresh([i], secrets: [:]).snapshot.instances[0].data?.glances
        #expect(d?.cpu == 12.5)
        #expect(d?.memory == 43.1)
        #expect(d?.disks.map(\.mount) == ["/mnt/user"])
        #expect(d?.disks.map(\.percent) == [71.2])
        #expect(d?.received == 2048)
        #expect(d?.sent == 512)
    }

    @Test func historyKeepsOnePointPerFiveMinutesForADay() async {
        let e = engine
        func points() async -> Int? { await e.refresh([i], secrets: [:]).snapshot.instances[0].data?.glances?.history.count }
        #expect(await points() == 1)
        clock.date += 10
        #expect(await points() == 1)
        clock.date += 300
        #expect(await points() == 2)
        clock.date += 86400
        #expect(await points() == 1)
    }

    @Test func fallsBackToAPIVersion3() async {
        let t = FakeTransport()
        for part in ["cpu", "mem", "fs"] { t.on("/api/3/\(part)", fixture: "glances-\(part).json") }
        t.on("/api/3/network", json: #"[{"interface_name":"eth0","rx":4000,"tx":1000,"time_since_update":2}]"#)
        let d = await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0].data?.glances
        #expect(d?.received == 2000)
        #expect(d?.sent == 500)
    }

    @Test func passwordIsSentAsBasicAuth() async {
        _ = await engine.refresh([i], secrets: [i.id: "me\npw"])
        #expect(t.requests[0].value(forHTTPHeaderField: "Authorization") == "Basic bWU6cHc=")
    }

    @Test func authFailure() async {
        t.on("http", status: 401, json: "")
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].status == .authFailed)
    }

    @Test func malformed() async {
        t.on("/api/4/mem", json: "[]")
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].status == .unreachable)
    }
}
