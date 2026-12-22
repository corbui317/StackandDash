import Foundation

public enum TestResult: Equatable, Sendable {
    case success
    case failure(String)
    case untrustedCertificate(fingerprint: String)
}

/// A test's answer and what it was asked about, so that editing any of that hides the answer.
public struct TestAnswer: Sendable {
    private let result: TestResult
    private let instance: Instance
    private let secret: String

    public init(_ result: TestResult, for instance: Instance, secret: String) {
        self.result = result
        self.instance = instance
        self.secret = secret
    }

    /// Nil once the address, pinned certificate or key differ. `instance` is nil while the address doesn't parse.
    public func result(for instance: Instance?, secret: String) -> TestResult? {
        instance?.baseURL == self.instance.baseURL && instance?.certPin == self.instance.certPin && secret == self.secret
            ? result : nil
    }
}

public struct RefreshResult: Sendable {
    public var snapshot: Snapshot
    public var alerts: [StackAlert]
}

public actor Engine {
    let transport: any Transport
    private let now: @Sendable () -> Date
    public private(set) var snapshot: Snapshot
    static let slowAfter: TimeInterval = 3

    public init(transport: any Transport, snapshot: Snapshot = Snapshot(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.transport = transport
        self.snapshot = snapshot
        self.now = now
    }

    private var last: Task<RefreshResult, Never>?
    /// What `last` will refresh with, while it is still waiting its turn.
    private(set) var next: (instances: [Instance], secrets: [UUID: String], unreadable: Set<UUID>, interval: TimeInterval)?

    /// Refreshes run one at a time, so failure counts and alerts never interleave, and at most one waits:
    /// asking again joins it, with the newest settings. Only the call that queued it gets its alerts, so they post once.
    /// `interval` is the current poll interval: a failure counts toward "down" only if that long has passed since the last one that did.
    /// `unreadable` names the instances whose key couldn't be read: they are reported as such and nothing is sent to them.
    public func refresh(_ instances: [Instance], secrets: [UUID: String], unreadable: Set<UUID> = [], interval: TimeInterval = 10) async -> RefreshResult {
        let joining = next != nil
        next = (instances, secrets, unreadable, interval)
        if joining, let last {
            var result = await last.value
            result.alerts = []
            return result
        }
        let previous = last
        let task = Task {
            _ = await previous?.value
            let (instances, secrets, unreadable, interval) = next!
            next = nil
            return await performRefresh(instances, secrets: secrets, unreadable: unreadable, interval: interval)
        }
        last = task
        return await task.value
    }

    private func performRefresh(_ instances: [Instance], secrets: [UUID: String], unreadable: Set<UUID>, interval: TimeInterval) async -> RefreshResult {
        let fetched = await withTaskGroup(of: (UUID, Result<IntegrationData, any Error>, TimeInterval).self) { group in
            for instance in instances {
                let client = client(instance, secret: secrets[instance.id] ?? "")
                let now = self.now
                let previous = snapshot.instances.first { $0.id == instance.id }?.data
                group.addTask {
                    if unreadable.contains(instance.id) { return (instance.id, .failure(KeyUnreadable()), 0) }
                    let start = now()
                    do {
                        let data = try await integration(instance.kind).fetch(client, now: start, previous: previous)
                        return (instance.id, .success(data), now().timeIntervalSince(start))
                    } catch {
                        return (instance.id, .failure(error), now().timeIntervalSince(start))
                    }
                }
            }
            var out: [UUID: (Result<IntegrationData, any Error>, TimeInterval)] = [:]
            for await (id, result, took) in group { out[id] = (result, took) }
            return out
        }

        let previous = Dictionary(snapshot.instances.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let date = now()
        snapshot = Snapshot(date: date, instances: instances.compactMap { instance in
            guard let (result, took) = fetched[instance.id] else { return nil }
            var s = InstanceSnapshot(id: instance.id, name: instance.name, kind: instance.kind, status: .ok)
            s.host = instance.baseURL.host ?? ""
            s.port = instance.baseURL.port ?? (instance.baseURL.scheme == "https" ? 443 : 80)
            switch result {
            case .success(let data):
                s.status = took > Self.slowAfter ? .slow : .ok
                s.data = data
                s.asOf = date
            case .failure(let error):
                (s.status, s.error) = Self.describe(error, secret: secrets[instance.id] ?? "")
                s.data = previous[instance.id]?.data
                s.asOf = previous[instance.id]?.asOf
                s.failures = previous[instance.id]?.failures ?? 0
                s.countedAt = previous[instance.id]?.countedAt
                // One second of slack for timer jitter. Manual refreshes in between update status but don't count.
                // Nothing was asked of the service when its key couldn't be read, so that doesn't count.
                if !(error is KeyUnreadable), s.countedAt.map({ date.timeIntervalSince($0) >= interval - 1 }) ?? true {
                    s.failures += 1
                    s.countedAt = date
                }
            }
            return s
        })
        let settings = Dictionary(instances.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let alerts = snapshot.instances.flatMap {
            AlertRules.alerts(from: previous[$0.id], to: $0, muted: settings[$0.id]?.mutedAlerts ?? [])
        }
        return RefreshResult(snapshot: snapshot, alerts: alerts)
    }

    public func test(_ instance: Instance, secret: String) async -> TestResult {
        do {
            try await integration(instance.kind).test(client(instance, secret: secret))
            return .success
        } catch CertificateError.untrusted(let fingerprint) {
            return .untrustedCertificate(fingerprint: fingerprint)
        } catch {
            return .failure(Self.describe(error, secret: secret).1)
        }
    }

    public func perform(_ action: Action, on instance: Instance, secret: String) async -> ActionResult {
        guard !instance.readOnly else {
            return .failure("\(instance.name) is read-only. Turn off Read-only in Settings to allow actions.")
        }
        do {
            try await integration(instance.kind).perform(action, client(instance, secret: secret))
            return .success
        } catch {
            return .failure(Self.describe(error, secret: secret).1)
        }
    }

    private func client(_ instance: Instance, secret: String) -> Client {
        Client(instance: instance, secret: secret, transport: transport, headers: integration(instance.kind).headers(secret: secret))
    }

    static func describe(_ error: any Error, secret: String) -> (Status, String) {
        var (status, text): (Status, String) = switch error {
        case APIError.auth(let code): (.authFailed, "Authentication failed (HTTP \(code)). Check the API key.")
        case let unread as KeyUnreadable: (.authFailed, unread.localizedDescription)
        case APIError.http(let code): (.unreachable, "The server answered with HTTP \(code).")
        case APIError.malformed(let path): (.unreachable, "Unexpected response from \(path). Is the address correct?")
        case APIError.message(let message): (.unreachable, message)
        case APIError.insecureHTTP: (.unreachable, "Plain http is only allowed for local network and Tailscale addresses. Use https for this one.")
        case CertificateError.untrusted: (.unreachable, "The server's certificate is not trusted. Edit this service in Settings and press Test to review it.")
        case CertificateError.changed(let fingerprint): (.unreachable, "The server's certificate has changed since you trusted it (now \(fingerprint)). The connection was refused. If you replaced it yourself, edit this service and choose Forget certificate.")
        default: (.unreachable, error.localizedDescription)
        }
        for part in secret.split(separator: "\n") { text = text.replacingOccurrences(of: part, with: "•••") }
        return (status, text)
    }
}
