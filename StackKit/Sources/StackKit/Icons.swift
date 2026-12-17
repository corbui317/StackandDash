import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Which dashboard-icons file belongs to an app or container.
public enum IconName {
    /// The set's names are the lowercase app names. A supported app uses its own; any other container uses its image's name.
    public static func slug(kind: AppKind?, image: String, name: String) -> String? {
        if let kind {
            switch kind {
            case .docker: return "docker"
            default: return kind.rawValue
            }
        }
        let base = image.split(separator: "@")[safe: 0]?.split(separator: "/").last?.split(separator: ":").first.map(String.init) ?? ""
        let slug = (base.isEmpty ? name : base).lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return slug.isEmpty ? nil : slug
    }

    static func url(_ slug: String) -> URL? {
        URL(string: "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/\(slug).png")
    }
}

/// Fetches app icons once, keeps them on disk, and never asks the network when the user turned downloads off.
public final class IconStore: @unchecked Sendable {
    private let directory: URL
    private let transport: any Transport
    private let lock = NSLock()
    private var inFlight: [String: Task<Data?, Never>] = [:]

    public init(directory: URL, transport: any Transport) {
        self.directory = directory.appendingPathComponent("icons")
        self.transport = transport
    }

    private func file(_ slug: String, _ ext: String = "png") -> URL { directory.appendingPathComponent("\(slug).\(ext)") }

    /// The cached icon, or one fetched now if downloads are on. nil when there is none, or the network is out.
    public func icon(slug: String, download: Bool) async -> Data? {
        if let cached = try? Data(contentsOf: file(slug)) { return cached }
        guard download, !FileManager.default.fileExists(atPath: file(slug, "missing").path), let url = IconName.url(slug) else { return nil }
        let task = lock.withLock { () -> Task<Data?, Never> in
            if let running = inFlight[slug] { return running }
            let task = Task { [directory, transport, self] () -> Data? in
                guard let (data, status) = try? await transport.send(URLRequest(url: url), pin: nil) else { return nil }
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                // Only a clean "no such icon" is remembered; a failure may pass.
                if status == 404 { try? Data().write(to: file(slug, "missing")); return nil }
                guard status == 200, !data.isEmpty else { return nil }
                try? data.write(to: file(slug), options: .atomic)
                return data
            }
            inFlight[slug] = task
            return task
        }
        let data = await task.value
        lock.withLock { inFlight[slug] = nil }
        return data
    }

    /// Keeps a copy of a file the user picked, so it keeps working after the sandbox grant ends. Returns the name to store.
    public func saveCustom(_ data: Data, for tile: String) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "custom-\(UUID().uuidString)"
        try data.write(to: file(name), options: .atomic)
        return name
    }

    public func custom(_ name: String) -> Data? { try? Data(contentsOf: file(name)) }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
