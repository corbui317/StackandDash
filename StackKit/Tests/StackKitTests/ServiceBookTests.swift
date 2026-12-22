import Foundation
import Testing
@testable import StackKit

/// The second `SecretStore`: keys in memory, with each operation able to fail.
final class MemorySecrets: SecretStore, @unchecked Sendable {
    struct Locked: Error {}
    var keys: [UUID: String] = [:]
    var failRead = false
    /// Writing this service's key fails.
    var failWrite: UUID?
    var failDelete = false
    var beforeFailedDelete: () -> Void = {}

    func secret(for id: UUID) throws -> String? {
        if failRead { throw Locked() }
        return keys[id]
    }
    func setSecret(_ secret: String, for id: UUID) throws {
        if failWrite == id { throw Locked() }
        keys[id] = secret
    }
    func deleteSecret(for id: UUID) throws {
        if failDelete {
            beforeFailedDelete()
            throw Locked()
        }
        keys[id] = nil
    }
}

struct ServiceBookTests {
    let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let secrets = MemorySecrets()

    private var list: URL { store.directory.appendingPathComponent("instances.json") }

    /// A directory where the file belongs makes every later write of the list fail.
    private func breakList() {
        try? FileManager.default.removeItem(at: list)
        try? FileManager.default.createDirectory(at: list, withIntermediateDirectories: true)
    }

    private func loaded(_ drafts: [DraftInstance] = []) throws -> ServiceBook {
        var book = ServiceBook(store: store, secrets: secrets)
        #expect(book.load() == nil)
        try book.save(drafts)
        return book
    }

    @Test func savesSeveralServicesAndTheirKeys() throws {
        let a = radarr("A"), b = radarr("B")
        let book = try loaded([DraftInstance(instance: a, secret: "ka"), DraftInstance(instance: b, secret: "kb")])
        #expect(book.instances == [a, b])
        #expect(try store.loadInstances() == [a, b])
        #expect(try book.key(for: b) == "kb")
    }

    @Test func noStoredKeyIsAnEmptyKeyButAFailedReadIsAnError() throws {
        let a = radarr()
        let book = try loaded()
        #expect(try book.key(for: a) == "")
        secrets.failRead = true
        #expect(throws: KeyUnreadable.self) { try book.key(for: a) }
    }

    @Test func refreshKeysNameTheUnreadableServices() throws {
        let a = radarr()
        let book = try loaded([DraftInstance(instance: a, secret: "k")])
        secrets.failRead = true
        #expect(book.keys().keys == [:])
        #expect(book.keys().unreadable == [a.id])
    }

    @Test func aKindWithoutSignInNeverTouchesTheKeychain() throws {
        let docker = Instance(name: "nas", kind: .docker, baseURL: URL(string: "http://nas.local:2375")!)
        secrets.failRead = true
        secrets.failWrite = docker.id
        secrets.failDelete = true
        var book = try loaded([DraftInstance(instance: docker, secret: "")])
        #expect(try book.key(for: docker) == "")
        #expect(book.keys().unreadable == [])
        try book.delete(docker.id)
        #expect(book.instances == [])
    }

    /// Glances may have a password, so not knowing is an error.
    @Test func aKindWithAnOptionalKeyStillReportsAFailedRead() throws {
        let glances = Instance(name: "g", kind: .glances, baseURL: URL(string: "http://nas.local:61208")!)
        let book = try loaded()
        secrets.failRead = true
        #expect(throws: KeyUnreadable.self) { try book.key(for: glances) }
    }

    @Test(arguments: ["", "\n"]) func aKeyThatCannotBeReadIsNotReplacedByABlankOne(blank: String) throws {
        var a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        secrets.failRead = true
        a.name = "Renamed"
        try book.save([DraftInstance(instance: a, secret: blank)])
        #expect(secrets.keys[a.id] == "k")
        #expect(book.instances.map(\.name) == ["Renamed"])
    }

    /// The Keychain may have unlocked between opening the editor and pressing Save.
    @Test func aBlankFieldTheEditorCouldNotFillKeepsTheKey() throws {
        let a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        try book.save([DraftInstance(instance: a, secret: "")], keyUnread: [a.id])
        #expect(secrets.keys[a.id] == "k")
        try book.save([DraftInstance(instance: a, secret: "new")], keyUnread: [a.id])
        #expect(secrets.keys[a.id] == "new")
    }

    @Test func aFailedKeyWriteChangesNothing() throws {
        let a = radarr("A"), b = radarr("B")
        var book = try loaded([DraftInstance(instance: a, secret: "old")])
        secrets.failWrite = b.id
        #expect(throws: (any Error).self) {
            try book.save([DraftInstance(instance: a, secret: "new"), DraftInstance(instance: b, secret: "kb")])
        }
        #expect(book.instances == [a])
        #expect(try store.loadInstances() == [a])
        #expect(secrets.keys == [a.id: "old"])
    }

    @Test func aFailedListWritePutsTheKeysBack() throws {
        let a = radarr("A"), b = radarr("B")
        var book = try loaded([DraftInstance(instance: a, secret: "old")])
        breakList()
        #expect(throws: (any Error).self) {
            try book.save([DraftInstance(instance: a, secret: "new"), DraftInstance(instance: b, secret: "kb")])
        }
        #expect(book.instances == [a])
        #expect(secrets.keys == [a.id: "old"])
    }

    @Test func deleteRemovesTheServiceAndItsKey() throws {
        let a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        try book.delete(a.id)
        #expect(book.instances == [])
        #expect(try store.loadInstances() == [])
        #expect(secrets.keys == [:])
    }

    @Test func deleteKeepsTheKeyWhenTheListCannotBeSaved() throws {
        let a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        breakList()
        #expect(throws: (any Error).self) { try book.delete(a.id) }
        #expect(book.instances == [a])
        #expect(secrets.keys == [a.id: "k"])
    }

    @Test func deleteKeepsTheServiceWhenItsKeyCannotBeDeleted() throws {
        let a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        secrets.failDelete = true
        #expect(throws: (any Error).self) { try book.delete(a.id) }
        #expect(book.instances == [a])
        #expect(try store.loadInstances() == [a])
    }

    @Test func memoryFollowsTheDiskWhenADeleteCannotBeUndone() throws {
        let a = radarr()
        var book = try loaded([DraftInstance(instance: a, secret: "k")])
        secrets.failDelete = true
        secrets.beforeFailedDelete = breakList
        #expect(throws: (any Error).self) { try book.delete(a.id) }
        #expect(book.instances == [])
    }

    @Test func anUnreadableKeyIsReportedAndNothingIsSent() async {
        let t = radarrTransport()
        let a = radarr()
        let engine = Engine(transport: t)
        _ = await engine.refresh([a], secrets: [a.id: "k"])
        let sent = t.requests.count
        for _ in 0..<2 {
            let s = await engine.refresh([a], secrets: [:], unreadable: [a.id], interval: 0).snapshot.instances[0]
            #expect(s.status == .authFailed)
            #expect(s.error == "Couldn't read the key from the Keychain.")
            #expect(s.data != nil)
            // The service isn't what failed, so it is never called down.
            #expect(!s.isDown)
        }
        #expect(t.requests.count == sent)
    }
}
