import Foundation

public struct GlancesData: Codable, Equatable, Sendable {
    public var cpu: Double
    public var memory: Double
    public var disks: [Disk]
    /// Bytes per second across all interfaces except loopback.
    public var received: Double
    public var sent: Double
    public var history: [Point]

    public struct Disk: Codable, Equatable, Identifiable, Sendable {
        public var mount: String
        public var percent: Double
        public var id: String { mount }
    }
    public struct Point: Codable, Equatable, Sendable {
        public var date: Date
        public var cpu: Double
        public var memory: Double
        public var received: Double
        public var sent: Double
    }
}

struct Glances: Integration {
    struct CPU: Decodable { var total: Double }
    struct Memory: Decodable { var percent: Double }
    struct FS: Decodable { var mnt_point: String; var percent: Double }
    struct Network: Decodable {
        var interface_name: String
        var bytes_recv_rate_per_sec: Double?
        var bytes_sent_rate_per_sec: Double?
        var rx: Double?
        var tx: Double?
        var time_since_update: Double?
    }

    func headers(secret: String) -> [String: String] {
        let parts = secret.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].isEmpty else { return [:] }
        return ["Authorization": "Basic " + Data("\(parts[0]):\(parts[1])".utf8).base64EncodedString()]
    }

    private func version(_ client: Client) async throws -> (Int, CPU) {
        do { return (4, try await client.get(CPU.self, "api/4/cpu")) }
        catch APIError.http(404) { return (3, try await client.get(CPU.self, "api/3/cpu")) }
    }

    func test(_ client: Client) async throws {
        _ = try await version(client)
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        let (v, cpu) = try await version(client)
        async let memCall = client.get(Memory.self, "api/\(v)/mem")
        async let fsCall = client.get([FS].self, "api/\(v)/fs")
        async let netCall = client.get([Network].self, "api/\(v)/network")
        let (mem, fs, net) = try await (memCall, fsCall, netCall)
        let interfaces = net.filter { $0.interface_name != "lo" }
        func rate(_ perSecond: Double?, _ total: Double?, _ n: Network) -> Double {
            perSecond ?? (total ?? 0) / max(n.time_since_update ?? 1, 0.001)
        }
        let received = interfaces.reduce(0) { $0 + rate($1.bytes_recv_rate_per_sec, $1.rx, $1) }
        let sent = interfaces.reduce(0) { $0 + rate($1.bytes_sent_rate_per_sec, $1.tx, $1) }

        var history = (previous?.glances?.history ?? []).filter { now.timeIntervalSince($0.date) < 86400 }
        if history.last.map({ now.timeIntervalSince($0.date) >= 300 }) ?? true {
            history.append(.init(date: now, cpu: cpu.total, memory: mem.percent, received: received, sent: sent))
        }
        return IntegrationData(glances: GlancesData(
            cpu: cpu.total, memory: mem.percent, disks: fs.map { .init(mount: $0.mnt_point, percent: $0.percent) },
            received: received, sent: sent, history: history))
    }
}
