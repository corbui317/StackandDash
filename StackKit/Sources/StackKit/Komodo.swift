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
        var labels: [String: String]?
        var ports: [Detector.Port]?
    }
    struct ServerItem: Decodable {
        struct Info: Decodable { var address: String?; var state: String? }
        var id: String
        var name: String?
        var info: Info?
    }

    func headers(secret: String) -> [String: String] {
        let parts = secret.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return ["X-Api-Key": String(parts[0]), "X-Api-Secret": parts.count > 1 ? String(parts[1]) : ""]
    }

    static func call(_ client: Client, _ endpoint: String, _ type: String, _ params: [String: String] = [:]) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: ["type": type, "params": params])
        return try await client.data(endpoint, method: "POST", body: body)
    }

    private static func servers(_ client: Client) async throws -> [ServerItem] {
        try client.decode([ServerItem].self, from: try await call(client, "read", "ListServers"), path: "read")
    }

    private static func containers(_ client: Client) async throws -> [ContainerItem] {
        try client.decode([ContainerItem].self, from: try await call(client, "read", "ListAllDockerContainers"), path: "read")
    }

    /// Only the machines and containers, for Find Services. Unlike the board, it fails if the servers can't be listed.
    static func topology(_ client: Client) async throws -> TopologyData {
        async let serverList = servers(client)
        async let containerList = containers(client)
        return topology(servers: try await serverList, containers: try await containerList.sorted { $0.name < $1.name }, source: client.instance)
    }

    func test(_ client: Client) async throws {
        _ = try client.decode([StackItem].self, from: try await Self.call(client, "read", "ListStacks"), path: "read")
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let stackData = Self.call(client, "read", "ListStacks")
        async let containerList = Self.containers(client)
        async let serverList = try? Self.servers(client)
        let stacks = try client.decode([StackItem].self, from: try await stackData, path: "read")
        let containers = try await containerList
        // shortcut: a failed ListServers only costs the server names (ids are shown instead), upgrade if Komodo versions differ here.
        let servers = await serverList ?? []
        let topology = Self.topology(servers: servers, containers: containers, source: client.instance)
        let outdated = Set(stacks.flatMap { $0.info.services ?? [] }.filter { $0.update_available == true }.compactMap(\.image))
        return IntegrationData(komodo: KomodoData(
            stacks: stacks.map { s in
                .init(id: s.id, name: s.name, state: s.info.state ?? "unknown",
                      updateAvailable: (s.info.services ?? []).contains { $0.update_available == true })
            },
            containers: containers.map { c in
                .init(server: c.server_id ?? "", name: c.name, image: c.image ?? "", state: c.state ?? "unknown",
                      status: c.status ?? "", updateAvailable: c.image.map(outdated.contains) ?? false)
            }.sorted { $0.name < $1.name }), topology: topology)
    }

    static func topology(servers: [ServerItem], containers: [ContainerItem], source: Instance) -> TopologyData {
        let managerHost = source.baseURL.host
        func key(_ raw: String) -> String { "\(source.id)/\(raw)" }
        return TopologyData(
            servers: servers.map {
                .init(id: key($0.id), source: source.id, name: $0.name ?? $0.id,
                      host: Detector.host(of: $0.info?.address, manager: managerHost, sameMachine: ["periphery"]),
                      online: $0.info?.state.map { $0 == "Ok" } ?? true)
            },
            containers: containers.map { c in
                .init(id: key("\(c.server_id ?? "")/\(c.name)"), source: source.id, serverID: key(c.server_id ?? ""), name: c.name,
                      image: c.image ?? "", state: c.state ?? "unknown", status: c.status ?? "",
                      stack: c.labels?["com.docker.compose.project"],
                      ports: (c.ports ?? []).compactMap { p in p.PrivatePort.map { .init(privatePort: $0, publicPort: p.PublicPort) } })
            })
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
