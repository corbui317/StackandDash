import Foundation
import Testing
@testable import StackKit

struct ContainersTests {
    let docker = Instance(name: "Docker host", kind: .docker, baseURL: URL(string: "http://192.168.1.20:2375")!)
    let portainer = Instance(name: "Portainer", kind: .portainer, baseURL: URL(string: "https://192.168.1.20:9443")!)
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t = FakeTransport()

    @Test func aDockerOnlySetupListsItsContainers() async {
        t.on("/containers/json", json: #"[{"Image":"ghost:5","Names":["/web"],"State":"running","Status":"Up"},{"Image":"postgres:16","Names":["/db"],"State":"exited","Status":"Exited (0)"}]"#)
        let sources = await Engine(transport: t).refresh([docker], secrets: [:]).snapshot.containerSources
        let rows = sources.flatMap(\.listedContainers)
        #expect(rows.map(\.container.name) == ["db", "web"])
        #expect(rows.map(\.container.isRunning) == [false, true])
        #expect(rows.allSatisfy { $0.restart == nil && $0.server == nil && $0.container.updateAvailable != true })
    }

    @Test func aPortainerOnlySetupListsItsContainersWithTheirServer() async {
        t.on("/api/endpoints", fixture: "portainer-endpoints.json")
        t.on("/api/endpoints/1/docker/containers/json", json: #"[{"Image":"ghost:5","Names":["/blog"],"State":"running","Status":"Up"}]"#)
        t.on("/api/endpoints/2/docker/containers/json", json: #"[{"Image":"jellyfin/jellyfin","Names":["/jellyfin"],"State":"running","Status":"Up"}]"#)
        let rows = await Engine(transport: t).refresh([portainer], secrets: [:]).snapshot.containerSources.flatMap(\.listedContainers)
        #expect(rows.map(\.container.name) == ["blog", "jellyfin"])
        #expect(rows.map(\.server) == ["local", "media-box"])
        #expect(rows.allSatisfy { $0.restart == nil })
    }

    @Test func komodoContainersKeepRestartAndUpdateMarks() async {
        t.on("ListStacks", json: #"[{"id":"1","name":"blog","info":{"state":"running","services":[{"image":"ghost:5","update_available":true}]}}]"#)
        t.on("ListServers", json: "[]")
        t.on("ListAllDockerContainers", json: #"[{"server_id":"srv1","name":"blog","image":"ghost:5","state":"running"}]"#)
        let instance = await Engine(transport: t).refresh([core], secrets: [:]).snapshot.containerSources[0]
        #expect(instance.listedContainers.map(\.restart) == [.restartContainer(server: "srv1", name: "blog")])
        #expect(instance.listedContainers.map(\.container.updateAvailable) == [true])
        #expect(instance.figures.map(\.text) == ["1 of 1", "1"])
    }

    @Test func aSourceThatNeverAnsweredIsNamedWithItsError() async {
        t.fail(.cannotConnectToHost)
        let snapshot = await Engine(transport: t).refresh([portainer], secrets: [:]).snapshot
        #expect(snapshot.board == nil)
        #expect(snapshot.unansweredSources.map(\.name) == ["Portainer"])
        #expect(snapshot.unansweredSources.first?.error != nil)
    }

    /// snapshot.json as the previous version wrote it: a second container list under `komodo`, and no update marks in the
    /// topology. A file that fails to load is replaced by an empty snapshot, which loses the Glances history.
    @Test func aSnapshotSavedByThePreviousVersionStillLoads() throws {
        let json = #"""
        {"date":700000000,"instances":[
         {"id":"6F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F","name":"Komodo","kind":"komodo","status":"ok","host":"nas","port":9120,"failures":0,"asOf":700000000,
          "data":{"komodo":{"stacks":[],"containers":[{"server":"s","name":"web","image":"ghost:5","state":"running","status":"Up","updateAvailable":true}]},
                  "topology":{"servers":[],"containers":[{"id":"6F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F/s/web","source":"6F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F","serverID":"6F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F/s","name":"web","image":"ghost:5","state":"running","status":"Up","ports":[]}]}}},
         {"id":"7F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F","name":"Glances","kind":"glances","status":"ok","host":"nas","port":61208,"failures":0,
          "data":{"glances":{"cpu":5,"memory":40,"disks":[],"received":1,"sent":2,"history":[{"date":699999000,"cpu":4,"memory":39,"received":1,"sent":2}]}}}]}
        """#
        let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: store.directory.appendingPathComponent("snapshot.json"))
        let loaded = store.loadSnapshot()
        #expect(loaded.instances.map(\.name) == ["Komodo", "Glances"])
        #expect(loaded.instances.first?.listedContainers.map(\.container.name) == ["web"])
        #expect(loaded.instances.last?.data?.glances?.history.map(\.cpu) == [4])
    }
}
