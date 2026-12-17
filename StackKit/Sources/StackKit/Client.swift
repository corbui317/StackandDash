import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum APIError: Error {
    case auth(Int)
    case http(Int)
    case malformed(String)
    case message(String)
    case insecureHTTP
}

/// One instance's connection: builds requests, checks status codes, decodes JSON.
struct Client: Sendable {
    let instance: Instance
    let secret: String
    let transport: any Transport
    var headers: [String: String] = [:]

    func data(_ path: String, query: [String: String] = [:], method: String = "GET", body: Data? = nil) async throws -> Data {
        var url = instance.baseURL.appendingPathComponent(path)
        if !query.isEmpty, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            url = parts.url ?? url
        }
        guard HostPolicy.allows(url) else { throw APIError.insecureHTTP }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let (data, status) = try await transport.send(request, pin: instance.certPin)
        switch status {
        case 200..<300: return data
        case 401, 403: throw APIError.auth(status)
        default: throw APIError.http(status)
        }
    }

    func get<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:]) async throws -> T {
        try decode(type, from: try await data(path, query: query), path: path)
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data, path: String) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw APIError.malformed(path) }
    }
}
