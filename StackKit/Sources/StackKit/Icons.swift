import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Which dashboard-icons file belongs to an app or container.
public enum IconName {
    /// Names known to exist in dashboard-icons. A container that isn't a supported app is looked up only if its name is here,
    /// so private image names never leave the machine.
    static let known: Set<String> = [
        "adguard-home", "audiobookshelf", "authelia", "authentik", "bazarr", "bitwarden", "calibre-web", "changedetection", "cloudflare",
        "code-server", "dozzle", "duplicati", "emby", "filebrowser", "firefly-iii", "flaresolverr", "freshrss", "ghost", "gitea", "gitlab",
        "gotify", "grafana", "heimdall", "home-assistant", "homepage", "immich", "influxdb", "jackett", "jellyfin", "joplin", "kavita",
        "lidarr", "lldap", "mariadb", "mealie", "memcached", "minio", "mongodb", "mosquitto", "mysql", "navidrome", "nextcloud",
        "nginx", "nginx-proxy-manager", "node-red", "ntfy", "organizr", "paperless-ngx", "pi-hole", "plausible", "portainer", "postgres",
        "postgresql", "prometheus", "qbittorrent", "readarr", "redis", "sabnzbd", "stirling-pdf", "syncthing", "tailscale", "traefik",
        "transmission", "unifi", "unmanic", "uptime-kuma", "vaultwarden", "wallabag", "watchtower", "wireguard", "wizarr", "zigbee2mqtt",
    ]

    /// The icon name for an app or container, or nil when none is known. A supported app uses its own name; any other
    /// container uses its image's name, but only if the set is known to have it.
    public static func slug(kind: AppKind?, image: String, name: String) -> String? {
        if let kind {
            switch kind {
            case .docker: return "docker"
            default: return kind.rawValue
            }
        }
        let base = Detector.imageName(image)
        let slug = base.isEmpty ? name.lowercased() : base
        return known.contains(slug) ? slug : nil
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

    /// Swaps a tile's picked icon for another, or for none. `choose` stores the new name and says whether that worked;
    /// only then is the old file deleted, so a saved choice never points at nothing.
    public func replaceCustom(_ old: String?, with data: Data?, choose: (String?) -> Bool) throws {
        let new = try data.map(saveCustom)
        guard choose(new), let old, old.hasPrefix("custom-") else { return }
        try? FileManager.default.removeItem(at: file(old))
    }

    /// Keeps a copy of a file the user picked, so it keeps working after the sandbox grant ends. Returns the name to store.
    func saveCustom(_ data: Data) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "custom-\(UUID().uuidString)"
        try data.write(to: file(name), options: .atomic)
        return name
    }

    public func custom(_ name: String) -> Data? { try? Data(contentsOf: file(name)) }
}
