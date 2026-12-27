import Foundation
#if canImport(Security)
import Security
#endif

/// Non-secret state shared by the app and its widgets: instance settings and the latest snapshot.
public struct SharedStore: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    #if canImport(Security)
    /// The team that actually signed this running code, nil for unsigned and ad-hoc builds.
    /// The build settings can name a team even when the binary isn't signed with it, so the signature is what counts.
    static var signingTeam: String? {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// `id` (an App Group or Keychain group from Info.plist) if it belongs to the team that signed this build, else nil.
    public static func teamScoped(_ id: String?) -> String? {
        guard let id, let team = signingTeam, id.hasPrefix(team + ".") else { return nil }
        return id
    }
    #endif

    #if canImport(Darwin)
    public static func standard() -> SharedStore {
        let fm = FileManager.default
        if let group = teamScoped(Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String),
           let url = fm.containerURL(forSecurityApplicationGroupIdentifier: group) {
            return SharedStore(directory: url)
        }
        return SharedStore(directory: fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    }
    #endif

    public func loadInstances() throws -> [Instance] {
        try load([Instance].self, "instances.json") ?? []
    }
    /// Moves an unreadable instances.json out of the way, so later saves can't destroy it. Returns where it went.
    public func setAsideInstances() throws -> URL { try setAside("instances") }
    public func saveInstances(_ instances: [Instance]) throws { try save(instances, "instances.json") }
    public func loadSnapshot() -> Snapshot { (try? load(Snapshot.self, "snapshot.json")) ?? Snapshot() }
    public func saveSnapshot(_ snapshot: Snapshot) throws { try save(snapshot, "snapshot.json") }
    public func loadBoardPrefs() throws -> BoardPrefs { try load(BoardPrefs.self, "board.json") ?? BoardPrefs() }
    /// The saved theme, for whoever needs nothing else; dark if it can't be read. Never moves the file.
    public func loadTheme() -> Theme { (try? loadBoardPrefs())?.theme ?? .dark }
    public func saveBoardPrefs(_ prefs: BoardPrefs) throws { try save(prefs, "board.json") }

    /// The board choices at launch. An unreadable file is moved aside; `blocked` means it couldn't be, so nothing may be saved over it.
    public func openBoardPrefs() -> (prefs: BoardPrefs, problem: String?, blocked: Bool) {
        do {
            return (try loadBoardPrefs(), nil, false)
        } catch {
            do {
                let backup = try setAside("board")
                return (BoardPrefs(), "StacknDash could not read your board and sidebar choices, so it kept the file as \(backup.path) and started with the defaults.", false)
            } catch let moveError {
                return (BoardPrefs(), "StacknDash could not read your board and sidebar choices or back up the file (\(moveError.localizedDescription)). Changes to them won't be saved.", true)
            }
        }
    }

    private func setAside(_ name: String) throws -> URL {
        let backup = directory.appendingPathComponent("\(name).unreadable-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: directory.appendingPathComponent("\(name).json"), to: backup)
        return backup
    }

    private func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T? {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    private func save<T: Encodable>(_ value: T, _ name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}
