import Foundation

public enum AppKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case radarr, sonarr, prowlarr, komodo, plex, seerr, tautulli, glances, portainer, docker
    public var id: String { rawValue }
    public var displayName: String { self == .docker ? "Docker Engine" : rawValue.capitalized }

    /// What this app asks for when signing in, in the order it is stored.
    public var signInFields: [SignInField] {
        switch self {
        case .komodo: [SignInField(label: "API key"), SignInField(label: "API secret", homepageKey: "secret")]
        // Glances often runs without a password.
        case .glances: [SignInField(label: "Username (optional)", hidden: false, required: false, homepageKey: "username"),
                        SignInField(label: "Password (optional)", required: false, homepageKey: "password")]
        case .plex: [SignInField(label: "Plex token")]
        case .portainer: [SignInField(label: "Access token")]
        case .docker: []
        case .radarr, .sonarr, .prowlarr, .seerr, .tautulli: [SignInField(label: "API key")]
        }
    }

    /// The stored secret as one value per sign-in field. Two values are one Keychain item, one per line.
    public func split(_ secret: String) -> [String] {
        let count = signInFields.count
        guard count > 1 else { return Array([secret].prefix(count)) }
        let parts = secret.split(separator: "\n", maxSplits: count - 1, omittingEmptySubsequences: false).map(String.init)
        return parts + Array(repeating: "", count: count - parts.count)
    }

    /// The secret to store for the values of the sign-in fields.
    public func join(_ values: [String]) -> String {
        values.map { $0.replacingOccurrences(of: "\n", with: "") }.joined(separator: "\n")
    }

    /// Every value inside a stored secret of any kind, for keeping them out of messages.
    static func values(in secret: String) -> [Substring] { secret.split(separator: "\n") }

    /// Whether `secret` holds enough to sign in.
    public func canSignIn(with secret: String) -> Bool {
        zip(signInFields, split(secret)).allSatisfy { field, value in !field.required || value.contains { !$0.isWhitespace } }
    }

    /// Where to find what this app asks for when signing in.
    public var keyHint: String {
        switch self {
        case .radarr, .sonarr, .prowlarr: "\(displayName): Settings > General > Security > API Key"
        case .komodo: "Komodo: Settings > Profile > API Keys (the key and its secret)"
        case .plex: "Plex: open an item, Get Info > View XML, and copy X-Plex-Token from the address"
        case .seerr: "Seerr: Settings > General > API Key"
        case .tautulli: "Tautulli: Settings > Web Interface > API key"
        case .glances: "Glances: only needed if you started it with a password"
        case .portainer: "Portainer: My account > Access tokens"
        case .docker: "Docker Engine needs no key"
        }
    }
}

/// One thing an app asks for when signing in.
public struct SignInField: Sendable {
    public let label: String
    /// Typed into a field that doesn't show it.
    public var hidden = true
    public var required = true
    /// What Homepage's services.yaml calls it.
    var homepageKey = "key"
}

/// Non-secret settings for one service instance. Secrets live in a `SecretStore`, keyed by `id`.
public struct Instance: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: AppKind
    public var baseURL: URL
    public var readOnly = false
    /// SHA-256 of the server certificate the user chose to trust.
    public var certPin: String?
    public var mutedAlerts: Set<AlertKind> = []

    public init(id: UUID = UUID(), name: String, kind: AppKind, baseURL: URL) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
    }

    // Fields added after the first release must be optional on disk, or older files stop loading.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(AppKind.self, forKey: .kind)
        baseURL = try c.decode(URL.self, forKey: .baseURL)
        readOnly = try c.decodeIfPresent(Bool.self, forKey: .readOnly) ?? false
        certPin = try c.decodeIfPresent(String.self, forKey: .certPin)
        mutedAlerts = try c.decodeIfPresent(Set<AlertKind>.self, forKey: .mutedAlerts) ?? []
    }
}

/// What makes two entries the same app: its kind and where it answers. The one definition, for adding apps and for suggesting them.
struct ServiceAddress {
    var kind: AppKind
    var host: String
    var port: Int
    var path = ""

    /// The scheme is left out: the port already tells http and https apart. A path on one side only still matches,
    /// as an app found on a server has none even when it is set up behind one.
    func matches(_ other: ServiceAddress) -> Bool {
        kind == other.kind && host.lowercased() == other.host.lowercased() && port == other.port
            && (path == other.path || path.isEmpty || other.path.isEmpty)
    }
}

extension Instance {
    var service: ServiceAddress {
        ServiceAddress(kind: kind, host: baseURL.host ?? "", port: baseURL.port ?? (baseURL.scheme?.lowercased() == "https" ? 443 : 80),
                       path: baseURL.path.split(separator: "/").joined(separator: "/"))
    }
}

public enum Status: String, Codable, Sendable {
    case ok, slow, authFailed, unreachable

    var severity: Int {
        switch self {
        case .ok: 0
        case .slow: 1
        case .authFailed: 2
        case .unreachable: 3
        }
    }
}

public struct IntegrationData: Codable, Equatable, Sendable {
    public var arr: ArrData?
    public var komodo: KomodoData?
    public var plex: PlexData?
    public var seerr: SeerrData?
    public var tautulli: TautulliData?
    public var prowlarr: ProwlarrData?
    public var glances: GlancesData?
    public var topology: TopologyData?
    public init(arr: ArrData? = nil, komodo: KomodoData? = nil, plex: PlexData? = nil, seerr: SeerrData? = nil, tautulli: TautulliData? = nil, prowlarr: ProwlarrData? = nil, glances: GlancesData? = nil, topology: TopologyData? = nil) {
        self.topology = topology
        self.glances = glances
        self.prowlarr = prowlarr
        self.arr = arr
        self.komodo = komodo
        self.plex = plex
        self.seerr = seerr
        self.tautulli = tautulli
    }
}

public struct InstanceSnapshot: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: AppKind
    public var status: Status
    public var error: String?
    /// When `data` was last fetched successfully.
    public var asOf: Date?
    public var data: IntegrationData?
    public var host: String = ""
    public var port: Int?
    /// Consecutive failed checks.
    public var failures = 0
    /// When the last failure that counted toward `failures` happened.
    var countedAt: Date?
    public var isDown: Bool { failures >= 2 }
}

public struct Snapshot: Codable, Equatable, Sendable {
    public var date: Date
    public var instances: [InstanceSnapshot]
    public init(date: Date = .distantPast, instances: [InstanceSnapshot] = []) {
        self.date = date
        self.instances = instances
    }

    /// Hosts with several instances where not one of them could be reached: shown as a single banner.
    public var unreachableHosts: [String] {
        Dictionary(grouping: instances, by: \.host)
            .filter { $0.value.count > 1 && $0.value.allSatisfy { $0.status == .unreachable } }
            .keys.sorted()
    }
}
