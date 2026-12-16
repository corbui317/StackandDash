import Foundation

public enum AppKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case radarr
    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }
}

/// Non-secret settings for one service instance. Secrets live in a `SecretStore`, keyed by `id`.
public struct Instance: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: AppKind
    public var baseURL: URL

    public init(id: UUID = UUID(), name: String, kind: AppKind, baseURL: URL) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
    }
}

public enum Status: String, Codable, Sendable {
    case ok, slow, authFailed, unreachable
}

public struct IntegrationData: Codable, Equatable, Sendable {
    public var arr: ArrData?
    public init(arr: ArrData? = nil) { self.arr = arr }
}

public struct InstanceSnapshot: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: AppKind
    public var status: Status
    public var error: String?
    /// When `data` was last fetched successfully.
    public var asOf: Date?
    public var data: IntegrationData?
}

public struct Snapshot: Codable, Equatable, Sendable {
    public var date: Date
    public var instances: [InstanceSnapshot]
    public init(date: Date = .distantPast, instances: [InstanceSnapshot] = []) {
        self.date = date
        self.instances = instances
    }
}
