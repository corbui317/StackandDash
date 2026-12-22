import Foundation

/// Docker Engine API and Portainer as topology sources, for people without Komodo.
struct DockerItem: Decodable {
    var Image: String
    var Names: [String]?
    var State: String?
    var Status: String?
    var Labels: [String: String]?
    var Ports: [Detector.Port]?

    func container(serverID: String, source: UUID) -> TopologyData.Container {
        let name = Names?.first.map { String($0.drop { $0 == "/" }) } ?? Image
        return .init(
            id: "\(serverID)/\(name)", source: source, serverID: serverID, name: name, image: Image,
            state: State ?? "unknown", status: Status ?? "", stack: Labels?["com.docker.compose.project"],
            ports: (Ports ?? []).compactMap { p in p.PrivatePort.map { .init(privatePort: $0, publicPort: p.PublicPort) } })
    }
}

/// One machine, one Docker Engine.
struct DockerEngine: Integration {
    func headers(secret: String) -> [String: String] { [:] }

    func test(_ client: Client) async throws {
        _ = try await client.get([DockerItem].self, "containers/json", query: ["limit": "1"])
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        let instance = client.instance
        let serverID = "\(instance.id)/local"
        let items = try await client.get([DockerItem].self, "containers/json", query: ["all": "true"])
        return IntegrationData(topology: TopologyData(
            servers: [.init(id: serverID, source: instance.id, name: instance.name, host: instance.baseURL.host, online: true)],
            containers: items.map { $0.container(serverID: serverID, source: instance.id) }))
    }
}

/// Every Portainer environment is a server.
struct Portainer: Integration {
    struct Environment: Decodable {
        var Id: Int
        var Name: String?
        var URL: String?
        var PublicURL: String?
        var Status: Int?
    }

    func headers(secret: String) -> [String: String] { ["X-API-Key": secret] }

    func test(_ client: Client) async throws {
        _ = try await client.get([Environment].self, "api/endpoints")
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        let instance = client.instance
        var data = TopologyData()
        for env in try await client.get([Environment].self, "api/endpoints") {
            let serverID = "\(instance.id)/\(env.Id)"
            let up = env.Status.map { $0 == 1 } ?? true
            let address = [env.PublicURL, env.URL].compactMap { $0 }.first { !$0.isEmpty }
            data.servers.append(.init(
                id: serverID, source: instance.id, name: env.Name ?? "Environment \(env.Id)",
                host: address == nil ? instance.baseURL.host : Detector.host(of: address, manager: instance.baseURL.host, sameMachine: []), online: up))
            // A down environment has nothing to ask.
            guard up else { continue }
            do {
                let items = try await client.get([DockerItem].self, "api/endpoints/\(env.Id)/docker/containers/json", query: ["all": "true"])
                data.containers += items.map { $0.container(serverID: serverID, source: instance.id) }
            } catch let error as CertificateError {
                throw error
            } catch {
                // One environment we can't read must not hide the others; it shows as offline.
                data.servers[data.servers.count - 1].online = false
            }
        }
        return IntegrationData(topology: data)
    }
}
