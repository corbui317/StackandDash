import Foundation

enum CertificateError: Error {
    case untrusted(fingerprint: String)
    case changed(fingerprint: String)
}

/// Trust on first use: without a pin the system decides; with a pin only that certificate is accepted.
enum CertificatePolicy {
    static func check(fingerprint: String, systemTrusted: Bool, pin: String?) throws {
        if let pin {
            guard fingerprint == pin else { throw CertificateError.changed(fingerprint: fingerprint) }
        } else if !systemTrusted {
            throw CertificateError.untrusted(fingerprint: fingerprint)
        }
    }
}

enum HostPolicy {
    static func allows(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "http" else { return url.scheme?.lowercased() == "https" }
        guard let host = url.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]")), !host.isEmpty else { return false }
        if host.contains(":") {
            return host == "::1" || ["fc", "fd", "fe8", "fe9", "fea", "feb"].contains { host.hasPrefix($0) }
        }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { UInt8($0) }
        if parts.count == 4, octets.count == 4 {
            switch (octets[0], octets[1]) {
            case (10, _), (127, _), (192, 168), (169, 254), (172, 16...31), (100, 64...127): return true
            default: return false
            }
        }
        if parts.count == 1 { return Int(host) == nil && !host.hasPrefix("0x") }
        return [".local", ".lan", ".home.arpa", ".internal", ".ts.net", ".localhost"].contains { host.hasSuffix($0) }
    }
}
