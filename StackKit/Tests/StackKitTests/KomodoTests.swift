import Foundation
import Testing
@testable import StackKit

struct KomodoTests {
    let i = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://nas.local:9120")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("ListStacks", fixture: "komodo-stacks.json")
        t.on("ListAllDockerContainers", fixture: "komodo-containers.json")
        t.on("ListServers", json: "[]")
        t.on("/execute", json: "{}")
        return t
    }()

    @Test func stacksAndContainersWithStatusAndUpdates() async {
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "key\nsecret"]).snapshot.instances[0]
        #expect(s.status == .ok)
        let k = s.data?.komodo
        #expect(k?.stacks.map(\.name) == ["media", "monitoring"])
        #expect(k?.stacks.map(\.state) == ["running", "down"])
        #expect(k?.stacks.map(\.updateAvailable) == [true, false])
        #expect(s.listedContainers.map(\.container.name) == ["glances", "radarr"])
        #expect(s.listedContainers.map(\.container.updateAvailable) == [false, true])
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-Api-Key") == "key" && $0.value(forHTTPHeaderField: "X-Api-Secret") == "secret" })
    }

    @Test func authFailure() async {
        t.on("/read", status: 401, json: "{}")
        #expect(await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0].status == .authFailed)
    }

    @Test func malformed() async {
        t.on("ListStacks", json: "{}")
        #expect(await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0].status == .unreachable)
    }

    @Test func unreachable() async {
        t.fail(.timedOut)
        #expect(await Engine(transport: t).refresh([i], secrets: [:]).snapshot.instances[0].status == .unreachable)
    }

    @Test func restartStack() async {
        #expect(await Engine(transport: t).perform(.restartStack(id: "66a1"), on: i, secret: "key\nsecret") == .success)
        let body = try? JSONSerialization.jsonObject(with: t.requests[0].httpBody!) as? NSDictionary
        #expect(body == ["type": "RestartStack", "params": ["stack": "66a1"]])
    }

    @Test func restartContainer() async {
        #expect(await Engine(transport: t).perform(.restartContainer(server: "srv1", name: "radarr"), on: i, secret: "key\nsecret") == .success)
        let body = try? JSONSerialization.jsonObject(with: t.requests[0].httpBody!) as? NSDictionary
        #expect(body == ["type": "RestartContainer", "params": ["server": "srv1", "container": "radarr"]])
    }

    @Test func readOnlyRefuses() async {
        var ro = i
        ro.readOnly = true
        _ = await Engine(transport: t).perform(.restartStack(id: "66a1"), on: ro, secret: "")
        #expect(t.requests.isEmpty)
    }

    @Test func bothSecretsAreRedactedFromErrors() {
        #expect(Engine.describe(APIError.message("bad kkk and sss"), secret: "kkk\nsss").1 == "bad ••• and •••")
    }
}
