import Foundation

public struct KomodoData: Codable, Equatable, Sendable {
    public var stacks: [Stack]
    public var containers: [Container]

    public struct Stack: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var state: String
        public var updateAvailable: Bool
    }

    public struct Container: Codable, Equatable, Identifiable, Sendable {
        public var server: String
        public var name: String
        public var image: String
        public var state: String
        public var status: String
        public var updateAvailable: Bool
        public var id: String { "\(server)/\(name)" }
    }
}

struct Komodo: Integration {
    struct StackItem: Decodable {
        struct Service: Decodable { var image: String?; var update_available: Bool? }
        struct Info: Decodable { var state: String?; var services: [Service]? }
        var id: String
        var name: String
        var info: Info
    }
    struct ContainerItem: Decodable {
        var server_id: String?
        var name: String
        var image: String?
        var state: String?
        var status: String?
    }

    func headers(secret: String) -> [String: String] {
        let parts = secret.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return ["X-Api-Key": String(parts[0]), "X-Api-Secret": parts.count > 1 ? String(parts[1]) : ""]
    }

    static func call(_ client: Client, _ endpoint: String, _ type: String, _ params: [String: String] = [:]) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: ["type": type, "params": params])
        return try await client.data(endpoint, method: "POST", body: body)
    }

    func test(_ client: Client) async throws {
        _ = try client.decode([StackItem].self, from: try await Self.call(client, "read", "ListStacks"), path: "read")
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let stackData = Self.call(client, "read", "ListStacks")
        async let containerData = Self.call(client, "read", "ListAllDockerContainers")
        let stacks = try client.decode([StackItem].self, from: try await stackData, path: "read")
        let containers = try client.decode([ContainerItem].self, from: try await containerData, path: "read")
        let outdated = Set(stacks.flatMap { $0.info.services ?? [] }.filter { $0.update_available == true }.compactMap(\.image))
        return IntegrationData(komodo: KomodoData(
            stacks: stacks.map { s in
                .init(id: s.id, name: s.name, state: s.info.state ?? "unknown",
                      updateAvailable: (s.info.services ?? []).contains { $0.update_available == true })
            },
            containers: containers.map { c in
                .init(server: c.server_id ?? "", name: c.name, image: c.image ?? "", state: c.state ?? "unknown",
                      status: c.status ?? "", updateAvailable: c.image.map(outdated.contains) ?? false)
            }.sorted { $0.name < $1.name }))
    }

    func perform(_ action: Action, _ client: Client) async throws {
        switch action {
        case .restartStack(let id):
            _ = try await Self.call(client, "execute", "RestartStack", ["stack": id])
        case .restartContainer(let server, let name):
            _ = try await Self.call(client, "execute", "RestartContainer", ["server": server, "container": name])
        default:
            throw APIError.message("Komodo does not support this action.")
        }
    }
}
