import Foundation
import Testing
@testable import StackKit

struct SharedStoreTests {
    let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

    /// Bug 2: instances.json as written before #18 added mutedAlerts (files from before #5 also lack readOnly).
    /// A failed load leaves the app with no instances, and its next save overwrites the file.
    @Test func loadsInstancesSavedByOlderVersions() throws {
        let json = #"[{"id":"6F1D3A0C-1B2E-4C5D-8E9F-0A1B2C3D4E5F","name":"Radarr","kind":"radarr","baseURL":"http://nas.local:7878","readOnly":false}]"#
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: store.directory.appendingPathComponent("instances.json"))
        let loaded = try store.loadInstances()
        #expect(loaded.map(\.name) == ["Radarr"])
        #expect(loaded.first?.readOnly == false)
        #expect(loaded.first?.mutedAlerts == [])
    }

    @Test func unreadableFileSurvivesTheNextSave() throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.directory.appendingPathComponent("instances.json"))
        #expect(throws: (any Error).self) { try store.loadInstances() }
        let backup = try store.setAsideInstances()
        try store.saveInstances([radarr()])
        #expect(try String(contentsOf: backup, encoding: .utf8) == "not json")
    }

    @Test func unreadableBoardChoicesAreSetAside() throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.directory.appendingPathComponent("board.json"))
        let opened = store.openBoardPrefs()
        #expect(opened.prefs == BoardPrefs())
        #expect(opened.problem != nil)
        #expect(!opened.blocked)
        try store.saveBoardPrefs(opened.prefs)
        let kept = try FileManager.default.contentsOfDirectory(atPath: store.directory.path).filter { $0.hasPrefix("board.unreadable-") }
        #expect(kept.count == 1)
        #expect(try String(contentsOf: store.directory.appendingPathComponent(kept[0]), encoding: .utf8) == "not json")
    }

    @Test func savedInstancesRoundTrip() throws {
        var i = radarr()
        i.readOnly = true
        i.mutedAlerts = [.down]
        try store.saveInstances([i])
        #expect(try store.loadInstances() == [i])
    }
}
