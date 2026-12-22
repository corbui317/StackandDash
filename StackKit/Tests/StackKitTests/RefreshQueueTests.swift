import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import StackKit

/// A transport that holds every request while closed, so a refresh can be kept running.
private actor Gate: Transport {
    let inner: FakeTransport
    private var closed = false
    private var held: [CheckedContinuation<Void, Never>] = []
    var isHolding: Bool { !held.isEmpty }

    init(_ inner: FakeTransport) { self.inner = inner }
    func close() { closed = true }
    func open() {
        closed = false
        held.forEach { $0.resume() }
        held = []
    }

    func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int) {
        if closed { await withCheckedContinuation { held.append($0) } }
        return try await inner.send(request, pin: pin)
    }
}

struct RefreshQueueTests {
    let t = radarrTransport()

    private func until(_ condition: () async -> Bool) async {
        while !(await condition()) { await Task.yield() }
    }

    /// Starts a refresh and returns once the engine has queued it, so calls arrive in a known order.
    private func queue(_ engine: Engine, _ instances: [Instance], interval: TimeInterval = 10) async -> Task<RefreshResult, Never> {
        let call = Task { await engine.refresh(instances, secrets: [:], interval: interval) }
        await until { await engine.next.map { $0.instances == instances && $0.interval == interval } ?? false }
        return call
    }

    @Test(.timeLimit(.minutes(1))) func requestsDuringARunningRefreshLeadToOneMoreWithTheNewestSettings() async {
        let gate = Gate(t)
        let engine = Engine(transport: gate)
        let apps = (1...8).map { radarr("Radarr \($0)", url: "http://nas\($0).local:7878") }
        await gate.close()
        let first = Task { await engine.refresh([apps[0]], secrets: [:]) }
        await until { await gate.isHolding }
        var calls: [Task<RefreshResult, Never>] = []
        for count in 1...apps.count { calls.append(await queue(engine, Array(apps.prefix(count)))) }
        await gate.open()

        #expect(await first.value.snapshot.instances.map(\.name) == ["Radarr 1"])
        for call in calls {
            #expect(await call.value.snapshot.instances.map(\.name) == apps.map(\.name))
        }
        // One for the running refresh and one per app for the single refresh after it.
        #expect(t.requests.filter { $0.url!.path == "/api/v3/system/status" }.count == 9)
    }

    @Test(.timeLimit(.minutes(1))) func joinedCallersDoNotRepeatAlerts() async {
        let gate = Gate(t)
        let engine = Engine(transport: gate)
        let i = radarr()
        _ = await engine.refresh([i], secrets: [:])
        t.fail(.timedOut)
        await gate.close()
        // These short intervals let both refreshes count a failure, so the second one finds the app down.
        let first = Task { await engine.refresh([i], secrets: [:], interval: 0) }
        await until { await gate.isHolding }
        var calls: [Task<RefreshResult, Never>] = []
        for interval in [0.1, 0.2, 0.3] { calls.append(await queue(engine, [i], interval: interval)) }
        await gate.open()

        var alerts = await first.value.alerts
        for call in calls { alerts += await call.value.alerts }
        #expect(alerts.map(\.kind) == [.down])
    }
}
