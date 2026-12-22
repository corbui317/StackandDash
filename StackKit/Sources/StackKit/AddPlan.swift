import Foundation

/// Apps about to be added together, and which of them will be saved: the one gate for the wizard, Find Services,
/// Homepage import and suggestions. It only ever adds: configured services are never changed.
public struct AddPlan: Sendable {
    public struct Pick: Identifiable, Sendable {
        public var draft: DraftInstance
        public fileprivate(set) var selected = true
        public var id: UUID { draft.id }
    }

    // What is configured is always passed in, never remembered: it can change while they are being looked over.
    public private(set) var picks: [Pick] = []

    public init() {}

    public func isAdded(_ pick: Pick, existing: [Instance]) -> Bool {
        existing.contains { $0.id == pick.id || $0.service.matches(pick.draft.service) }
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

    /// Everything comes through here, and the same app twice is kept once. `select` is for Homepage import and
    /// `byHand`, where the user asked for this app; finding it again keeps their tick as it was.
    /// What was typed by hand (name, address, read-only, alerts) replaces what was found, but a blank key never replaces a known one.
    /// Returns the names of those already configured, so the user can be told why nothing new appeared.
    @discardableResult
    public mutating func add(_ drafts: [DraftInstance], existing: [Instance], select: Bool = false, byHand: Bool = false) -> [String] {
        var known: [String] = []
        for draft in drafts {
            let service = draft.service
            if existing.contains(where: { $0.service.matches(service) }) { known.append(draft.instance.name) }
            if let i = picks.firstIndex(where: { $0.draft.service.matches(service) }) {
                if select || byHand { picks[i].selected = true }
                if byHand {
                    var typed = draft.instance
                    typed.id = picks[i].id
                    typed.certPin = typed.certPin ?? picks[i].draft.instance.certPin
                    picks[i].draft.instance = typed
                } else if picks[i].draft.fromContainer && !draft.fromContainer {
                    // A written address knows the path; without it a second app on this port would be lost.
                    picks[i].draft.instance.baseURL = draft.instance.baseURL
                }
                if !draft.fromContainer { picks[i].draft.fromContainer = false }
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
}
