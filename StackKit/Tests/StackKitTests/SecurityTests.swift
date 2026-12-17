import Foundation
import Testing
@testable import StackKit
#if canImport(Network)
import Network
#endif

struct SecurityTests {
    func instance(pin: String?, url: String = "https://nas.local:7878") -> Instance {
        var i = radarr(url: url)
        i.certPin = pin
        return i
    }
    func transport(cert: String, trusted: Bool = false) -> FakeTransport {
        let t = radarrTransport()
        t.certificate = (cert, trusted)
        return t
    }

    @Test func untrustedCertAsksForTrust() async {
        let result = await Engine(transport: transport(cert: "aa11")).test(instance(pin: nil), secret: "k")
        #expect(result == .untrustedCertificate(fingerprint: "aa11"))
    }

    @Test func pinMatchConnects() async {
        #expect(await Engine(transport: transport(cert: "aa11")).test(instance(pin: "aa11"), secret: "k") == .success)
    }

    @Test(arguments: [false, true])
    func pinMismatchIsRefusedAndReported(systemTrusted: Bool) async {
        let i = instance(pin: "aa11")
        let s = await Engine(transport: transport(cert: "bb22", trusted: systemTrusted)).refresh([i], secrets: [:]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.error?.contains("certificate has changed") == true)
    }

    @Test func trustedCertNeedsNoPin() async {
        #expect(await Engine(transport: transport(cert: "aa11", trusted: true)).test(instance(pin: nil), secret: "k") == .success)
    }

    @Test(arguments: ["http://192.168.1.10:7878", "http://10.0.0.4", "http://172.20.1.1", "http://100.101.102.103", "http://nas", "http://nas.local", "http://box.tail1234.ts.net", "http://127.0.0.1:7878", "http://[fd7a:115c:a1e0::1]:7878"])
    func httpAllowedOnLocalAndTailscale(url: String) async {
        #expect(await Engine(transport: radarrTransport()).test(instance(pin: nil, url: url), secret: "k") == .success)
    }

    @Test(arguments: ["http://example.com", "http://8.8.8.8", "http://100.200.1.1", "http://172.40.1.1", "http://10.evil.com", "http://[2001:4860::8888]", "http://fd.example.com"])
    func httpRefusedElsewhereBeforeAnythingIsSent(url: String) async {
        let t = radarrTransport()
        guard case .failure(let message) = await Engine(transport: t).test(instance(pin: nil, url: url), secret: "k") else { Issue.record("expected refusal"); return }
        #expect(message.contains("https"))
        #expect(t.requests.isEmpty)
    }

    #if canImport(Network)
    /// Bug 4 check (did not reproduce): leading-zero octets are read as decimal by Network.framework, which URLSession
    /// connects through on Apple platforms (inet_aton would read them as octal). HostPolicy must judge the same address.
    @Test(arguments: ["010.1.1.1", "0100.64.1.1", "0172.016.1.1", "0177.0.0.1", "0x0a.1.1.1", "10.1", "167772161"])
    func httpPolicyMatchesTheAddressURLSessionConnectsTo(host: String) {
        let connectsTo = Network.IPv4Address(host).map { "\($0)" } ?? host
        func allowed(_ host: String) -> Bool { HostPolicy.allows(URL(string: "http://\(host):7878")!) }
        #expect(!allowed(host) || allowed(connectsTo))
    }
    #endif
}
