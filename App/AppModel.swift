import StackKit
import SwiftUI

@MainActor @Observable
final class AppModel {
    private(set) var instances: [Instance] = []
    private(set) var snapshot: Snapshot
    var errorMessage: String?

    private let store = SharedStore.standard()
    private let secrets: any SecretStore
    private let engine: Engine

    init() {
        let group = Bundle.main.object(forInfoDictionaryKey: "KeychainGroup") as? String
        secrets = KeychainStore(accessGroup: group.flatMap { $0.hasPrefix("com.") ? nil : $0 })
        let saved = store.loadSnapshot()
        snapshot = saved
        engine = Engine(transport: URLSessionTransport(), snapshot: saved)
        do { instances = try store.loadInstances() } catch { errorMessage = "Could not read your instances: \(error.localizedDescription)" }
    }

    func refresh() async {
        let current = instances
        var keys: [UUID: String] = [:]
        for instance in current {
            keys[instance.id] = try? secrets.secret(for: instance.id)
        }
        let result = await engine.refresh(current, secrets: keys)
        snapshot = result.snapshot
        try? store.saveSnapshot(snapshot)
    }

    func secret(for instance: Instance) -> String {
        (try? secrets.secret(for: instance.id)) ?? ""
    }

    func test(_ instance: Instance, secret: String) async -> TestResult {
        await engine.test(instance, secret: secret)
    }

    /// Returns false (and sets `errorMessage`) if nothing could be saved.
    @discardableResult
    func save(_ instance: Instance, secret: String) -> Bool {
        var updated = instances
        if let i = updated.firstIndex(where: { $0.id == instance.id }) { updated[i] = instance } else { updated.append(instance) }
        do {
            try secrets.setSecret(secret, for: instance.id)
            try store.saveInstances(updated)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        instances = updated
        Task { await refresh() }
        return true
    }

    func delete(_ instance: Instance) {
        let updated = instances.filter { $0.id != instance.id }
        do {
            try store.saveInstances(updated)
            try secrets.deleteSecret(for: instance.id)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        instances = updated
        Task { await refresh() }
    }
}
