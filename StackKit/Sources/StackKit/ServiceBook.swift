import Foundation

/// A saved key that could not be read. Not the same as having none, so it must never be used, or saved, as an empty key.
public struct KeyUnreadable: LocalizedError, Sendable {
    var reason: String?
    public var errorDescription: String? {
        "Couldn't read the key from the Keychain." + (reason.map { " (\($0))" } ?? "")
    }
}

/// The saved services and their keys: the one place that changes them, so the list on disk, the list in memory and the keys stay in step.
public struct ServiceBook: Sendable {
    public private(set) var instances: [Instance] = []
    /// Set when instances.json is unreadable and could not be moved aside.
    private var blocked = false
    private let store: SharedStore
    private let secrets: any SecretStore

    public init(store: SharedStore, secrets: any SecretStore) {
        self.store = store
        self.secrets = secrets
    }

    private struct Blocked: LocalizedError {
        var errorDescription: String? { "Your saved services could not be read, so changes are turned off to protect the file." }
    }

    /// Reads the saved services. Returns what to tell the user if the file couldn't be read.
    public mutating func load() -> String? {
        do {
            instances = try store.loadInstances()
            return nil
        } catch {
            do {
                let backup = try store.setAsideInstances()
                return "StacknDash could not read your saved services, so it kept the file as \(backup.path) and started with an empty list. Nothing was deleted."
            } catch let moveError {
                blocked = true
                return "StacknDash could not read your saved services or back up the file (\(moveError.localizedDescription)). Changes are turned off so the file isn't overwritten."
            }
        }
    }

    /// Empty for a service with no stored key; throws `KeyUnreadable` when the read itself fails.
    /// A kind that signs in with nothing has no key, so a locked Keychain can't get in its way.
    public func key(for instance: Instance) throws -> String {
        guard !instance.kind.signInFields.isEmpty else { return "" }
        do {
            return try secrets.secret(for: instance.id) ?? ""
        } catch {
            throw KeyUnreadable(reason: error.localizedDescription)
        }
    }

    /// Every service's key for a refresh, and the services whose key couldn't be read.
    public func keys() -> (keys: [UUID: String], unreadable: Set<UUID>) {
        var keys: [UUID: String] = [:]
        var unreadable: Set<UUID> = []
        for instance in instances {
            do { keys[instance.id] = try key(for: instance) } catch { unreadable.insert(instance.id) }
        }
        return (keys, unreadable)
    }

    /// Adds or updates several services, writing the list once. On failure the keys are put back and nothing changes.
    /// A blank key leaves the stored one alone when that can't be read now, or couldn't when editing began (`keyUnread`).
    public mutating func save(_ drafts: [DraftInstance], keyUnread: Set<UUID> = []) throws {
        guard !blocked else { throw Blocked() }
        var updated = instances
        /// What each written key held before; a key that couldn't be read can't be put back.
        var before: [(id: UUID, key: String?)] = []
        do {
            for draft in drafts {
                let id = draft.instance.id
                if let i = updated.firstIndex(where: { $0.id == id }) { updated[i] = draft.instance } else { updated.append(draft.instance) }
                if draft.instance.kind.signInFields.isEmpty { continue }
                let blank = draft.secret.allSatisfy(\.isWhitespace)
                if blank, keyUnread.contains(id) { continue }
                do {
                    let old = try secrets.secret(for: id)
                    before.append((id, old))
                } catch {
                    if blank { continue }
                }
                try secrets.setSecret(draft.secret, for: id)
            }
            try store.saveInstances(updated)
        } catch {
            for old in before.reversed() {
                if let key = old.key { try? secrets.setSecret(key, for: old.id) } else { try? secrets.deleteSecret(for: old.id) }
            }
            throw error
        }
        instances = updated
    }

    /// Removes a service and its key. If the key can't be deleted the service stays, so it can be tried again.
    public mutating func delete(_ id: UUID) throws {
        guard !blocked else { throw Blocked() }
        let updated = instances.filter { $0.id != id }
        let keyless = instances.contains { $0.id == id && $0.kind.signInFields.isEmpty }
        try store.saveInstances(updated)
        do {
            // Earlier versions stored a blank key for these too; clearing it is only tidying up.
            if keyless { try? secrets.deleteSecret(for: id) } else { try secrets.deleteSecret(for: id) }
        } catch {
            // If the list can't be put back either, memory follows the disk.
            do { try store.saveInstances(instances) } catch { instances = updated }
            throw error
        }
        instances = updated
    }
}
