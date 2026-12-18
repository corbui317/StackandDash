import Foundation

/// What the wizard has found, and what it will save. It only ever adds: configured services are never changed.
public struct WizardPlan: Sendable {
    public struct Pick: Identifiable, Sendable {
        public var draft: DraftInstance
        public fileprivate(set) var selected = true
        public var id: UUID { draft.id }
    }

    // What is configured is always passed in, never remembered: it can change while the wizard is open.
    public private(set) var picks: [Pick] = []

    public init() {}

    public func isAdded(_ pick: Pick, existing: [Instance]) -> Bool {
        existing.contains { $0.id == pick.id || Self.same($0, pick.draft.instance) }
    }

    /// A configured kind turning up somewhere new, like a second Radarr.
    public func isAnotherInstance(_ pick: Pick, existing: [Instance]) -> Bool {
        !isAdded(pick, existing: existing) && existing.contains { $0.kind == pick.draft.instance.kind }
    }

    /// Ticked and not configured yet: what gets a card to enter a key on.
    public func cards(existing: [Instance]) -> [DraftInstance] {
        picks.filter { $0.selected && !isAdded($0, existing: existing) }.map(\.draft)
    }

    /// The cards that can sign in. The rest are left out, or they would be reported as down.
    public func toSave(existing: [Instance]) -> [DraftInstance] {
        cards(existing: existing).filter { $0.instance.kind.canSignIn(with: $0.secret) }
    }

    /// Detection, Homepage import and adding by hand all come through here. `select` is for the last two,
    /// where the user asked for this app; finding it again keeps their tick as it was.
    /// Returns the names of those already configured, so the user can be told why nothing new appeared.
    @discardableResult
    public mutating func add(_ drafts: [DraftInstance], existing: [Instance], select: Bool = false) -> [String] {
        var known: [String] = []
        for draft in drafts {
            if existing.contains(where: { Self.same($0, draft.instance) }) { known.append(draft.instance.name) }
            if let i = picks.firstIndex(where: { Self.same($0.draft.instance, draft.instance) }) {
                if select { picks[i].selected = true }
                if draft.secret.contains(where: { !$0.isWhitespace }) {
                    picks[i].draft.secret = draft.secret
                    if let pin = draft.instance.certPin { picks[i].draft.instance.certPin = pin }
                }
            } else {
                picks.append(Pick(draft: draft))
            }
        }
        return known
    }

    /// The result of the Connect step: the server itself, then what was found on it.
    public mutating func connected(_ source: DetectSource, _ server: DraftInstance, found: [DraftInstance], existing: [Instance]) {
        // Komodo Core finds its own container, often under another address than the one entered.
        let apps = source == .komodo ? found.filter { $0.instance.kind != .komodo } : found
        add([server] + apps, existing: existing)
    }

    public mutating func setSelected(_ on: Bool, _ id: UUID) {
        guard let i = picks.firstIndex(where: { $0.id == id }) else { return }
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
