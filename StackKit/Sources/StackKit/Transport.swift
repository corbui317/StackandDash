import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The network seam. Returns the body and the HTTP status code.
public protocol Transport: Sendable {
    func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int)
}

public final class URLSessionTransport: NSObject, Transport, URLSessionTaskDelegate {
    private let session: URLSession

    public override init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }

    public func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request, delegate: self)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http.statusCode)
    }

    // API keys travel in custom headers, so never follow a redirect to another origin.
    public func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        let old = task.originalRequest?.url, new = request.url
        return old?.host == new?.host && old?.port == new?.port && old?.scheme == new?.scheme ? request : nil
    }
}
