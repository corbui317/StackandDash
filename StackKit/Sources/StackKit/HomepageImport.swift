import Foundation
import Yams

/// An instance found by import or auto-detect, waiting for the user to review and save it.
public struct DraftInstance: Identifiable, Equatable, Sendable {
    public var instance: Instance
    public var secret: String
    /// The address was worked out from a container, so its path is a guess.
    var fromContainer = false
    public var id: UUID { instance.id }
    var service: ServiceAddress {
        var service = instance.service
        if fromContainer { service.path = nil }
        return service
    }

    public init(instance: Instance, secret: String) {
        self.instance = instance
        self.secret = secret
    }
}

public enum HomepageImport {
    public struct Result: Sendable {
        public var drafts: [DraftInstance] = []
        public var skipped: [String] = []
    }

    struct NotAServiceList: LocalizedError {
        var errorDescription: String? { "This doesn't look like a Homepage services.yaml file." }
    }

    public static func parse(_ text: String) throws -> Result {
        // No scalar types: every value stays the text in the file, so a password of 0123 keeps its zero.
        guard let groups = try Yams.load(yaml: text, .default, Constructor([:])) as? [Any] else { throw NotAServiceList() }
        var result = Result()
        walk(groups, into: &result)
        return result
    }

    private static func walk(_ entries: [Any], into result: inout Result) {
        for case let entry as [AnyHashable: Any] in entries {
            for (key, value) in entry {
                let name = "\(key)"
                if let children = value as? [Any] {
                    walk(children, into: &result)
                } else if let service = value as? [AnyHashable: Any] {
                    var widgets = (service["widgets"] as? [[AnyHashable: Any]]) ?? []
                    if let widget = service["widget"] as? [AnyHashable: Any] { widgets.insert(widget, at: 0) }
                    if widgets.isEmpty { result.skipped.append("\(name) (no widget)") }
                    for widget in widgets { add(name, widget, into: &result) }
                }
            }
        }
    }

    private static func add(_ name: String, _ widget: [AnyHashable: Any], into result: inout Result) {
        // Homepage placeholders are filled from its own environment, which we don't have.
        func value(_ key: String) -> String {
            guard let raw = widget[key].map({ "\($0)" }), !raw.contains("{{") else { return "" }
            return raw
        }
        let type = value("type").lowercased()
        let kind = ["overseerr", "jellyseerr"].contains(type) ? .seerr : AppKind(rawValue: type)
        guard let kind else { return result.skipped.append("\(name) (\(type.isEmpty ? "unknown" : type))") }
        guard let url = URL(string: value("url")), url.host != nil else { return result.skipped.append("\(name) (no usable url)") }
        let secret = kind.join(kind.signInFields.map { value($0.homepageKey) })
        result.drafts.append(DraftInstance(instance: Instance(name: name, kind: kind, baseURL: url), secret: secret))
    }
}
