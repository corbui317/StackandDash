import Foundation

/// What the wizard has found, and what it will save. It only ever adds: configured services are never changed.
public struct WizardPlan: Sendable {
    public struct Pick: Identifiable, Sendable {
        public var draft: DraftInstance
        public let alreadyAdded: Bool
        public fileprivate(set) var selected: Bool
        public var id: UUID { draft.id }
    }

    private let existing: [Instance]
    public private(set) var picks: [Pick] = []

    public init(existing: [Instance]) { self.existing = existing }

    public var toSave: [DraftInstance] { picks.filter { $0.selected && !$0.alreadyAdded }.map(\.draft) }

    /// A configured kind turning up somewhere new, like a second Radarr.
    public func isAnotherInstance(_ pick: Pick) -> Bool {
        !pick.alreadyAdded && existing.contains { $0.kind == pick.draft.instance.kind }
    }

    /// Detection, Homepage import and adding by hand all come through here.
    /// Returns the names of those already configured, so the user can be told why nothing new appeared.
    @discardableResult
    public mutating func add(_ drafts: [DraftInstance]) -> [String] {
        var known: [String] = []
        for draft in drafts {
            if existing.contains(where: { Self.same($0, draft.instance) }) { known.append(draft.instance.name) }
            if let i = picks.firstIndex(where: { Self.same($0.draft.instance, draft.instance) }) {
                // Same app again: tick it, and take the key if this time there is one.
                picks[i].selected = !picks[i].alreadyAdded
                if draft.secret.contains(where: { !$0.isWhitespace }) { picks[i].draft.secret = draft.secret }
            } else {
                let added = existing.contains { Self.same($0, draft.instance) }
                picks.append(Pick(draft: draft, alreadyAdded: added, selected: !added))
            }
        }
        return known
    }

    public mutating func setSelected(_ on: Bool, _ id: UUID) {
        guard let i = picks.firstIndex(where: { $0.id == id }), !picks[i].alreadyAdded else { return }
        picks[i].selected = on
    }

    /// The key entered for a pick, and the certificate the user chose to trust for it.
    public mutating func update(_ draft: DraftInstance) {
        guard let i = picks.firstIndex(where: { $0.id == draft.id }) else { return }
        picks[i].draft = draft
    }

    /// Same kind and address. The scheme is left out: the port already tells http and https apart.
    private static func same(_ a: Instance, _ b: Instance) -> Bool {
        func address(_ url: URL) -> String {
            let port = url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
            return "\(url.host?.lowercased() ?? ""):\(port)/\(url.path.split(separator: "/").joined(separator: "/"))"
        }
        return a.kind == b.kind && address(a.baseURL) == address(b.baseURL)
    }
}
