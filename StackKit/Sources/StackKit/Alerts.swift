import Foundation

public enum AlertKind: String, Codable, CaseIterable, Sendable {
    case down, recovered, newRequest, failedDownload
}

public struct StackAlert: Equatable, Sendable {
    public var kind: AlertKind
    public var instanceName: String
    public var title: String
    public var body: String
}

enum AlertRules {
    /// Alerts for what changed between two checks of the same instance. No previous check means no alerts.
    static func alerts(from old: InstanceSnapshot?, to new: InstanceSnapshot, muted: Set<AlertKind>) -> [StackAlert] {
        guard let old else { return [] }
        var out: [StackAlert] = []
        func add(_ kind: AlertKind, _ title: String, _ body: String) {
            guard !muted.contains(kind) else { return }
            out.append(StackAlert(kind: kind, instanceName: new.name, title: title, body: body))
        }
        if new.isDown && !old.isDown { add(.down, "\(new.name) is down", new.error ?? "") }
        if old.isDown && new.error == nil { add(.recovered, "\(new.name) is back", "It is answering again.") }
        guard new.error == nil, let before = old.data, let after = new.data else { return out }
        if let was = before.seerr, let now = after.seerr {
            let newest = (was.pending + was.recent).map(\.id).max() ?? 0
            for request in now.pending where request.id > newest {
                add(.newRequest, "New request on \(new.name)", "\(request.requestedBy) requested \(request.title)")
            }
        }
        if let was = before.arr, let now = after.arr {
            let known = Set(was.queue.filter(\.failed).map(\.id))
            for item in now.queue where item.failed && !known.contains(item.id) {
                add(.failedDownload, "Download failed on \(new.name)", item.title)
            }
        }
        return out
    }
}
