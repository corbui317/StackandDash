import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Security)
import CryptoKit
import Security
#endif

/// The network seam. Returns the body and the HTTP status code.
public protocol Transport: Sendable {
    func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int)
}

public final class URLSessionTransport: Transport, @unchecked Sendable {
    private let lock = NSLock()
    // One session per pin, so a connection opened under one trust decision is never reused under another.
    private var sessions: [String: URLSession] = [:]

    public init() {}

    private func session(pin: String?) -> URLSession {
        lock.withLock {
            if let session = sessions[pin ?? ""] { return session }
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            let session = URLSession(configuration: config)
            sessions[pin ?? ""] = session
            return session
        }
    }

    public func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int) {
        let delegate = TaskDelegate(pin: pin)
        do {
            let (data, response) = try await session(pin: pin).data(for: request, delegate: delegate)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (data, http.statusCode)
        } catch {
            throw delegate.certificateError ?? error
        }
    }
}

private final class TaskDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let pin: String?
    private let lock = NSLock()
    private var stored: (any Error)?
    var certificateError: (any Error)? { lock.withLock { stored } }

    init(pin: String?) { self.pin = pin }

    // API keys travel in custom headers, so never follow a redirect to another origin.
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        let old = task.originalRequest?.url, new = request.url
        return old?.host == new?.host && old?.port == new?.port && old?.scheme == new?.scheme ? request : nil
    }

    #if canImport(Security)
    func urlSession(
        _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
        else { return (.performDefaultHandling, nil) }
        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
        let fingerprint = digest.map { String(format: "%02x", $0) }.joined()
        do {
            try CertificatePolicy.check(fingerprint: fingerprint, systemTrusted: SecTrustEvaluateWithError(trust, nil), pin: pin)
            return (.useCredential, URLCredential(trust: trust))
        } catch {
            lock.withLock { stored = error }
            return (.cancelAuthenticationChallenge, nil)
        }
    }
    #endif
}
