import Foundation

/// Non-secret state shared by the app and its widgets: instance settings and the latest snapshot.
public struct SharedStore: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    #if canImport(Darwin)
    public static func standard() -> SharedStore {
        let fm = FileManager.default
        if let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String,
           !group.hasPrefix("com."), // unsigned/ad-hoc builds have no team prefix
           let url = fm.containerURL(forSecurityApplicationGroupIdentifier: group) {
            return SharedStore(directory: url)
        }
        return SharedStore(directory: fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    }
    #endif

    public func loadInstances() throws -> [Instance] {
        try load([Instance].self, "instances.json") ?? []
    }
    /// Moves an unreadable instances.json out of the way, so later saves can't destroy it. Returns where it went.
    public func setAsideInstances() throws -> URL {
        let backup = directory.appendingPathComponent("instances.unreadable-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: directory.appendingPathComponent("instances.json"), to: backup)
        return backup
    }
    public func saveInstances(_ instances: [Instance]) throws { try save(instances, "instances.json") }
    public func loadSnapshot() -> Snapshot { (try? load(Snapshot.self, "snapshot.json")) ?? Snapshot() }
    public func saveSnapshot(_ snapshot: Snapshot) throws { try save(snapshot, "snapshot.json") }

    private func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T? {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    private func save<T: Encodable>(_ value: T, _ name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}
