import Foundation

/// What an instance's widget says on the Instances page. Small shows one figure, medium two and the activity line,
/// large the figures and the rows.
public struct WidgetContent: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public var title: String
        public var detail: String?
        /// 0 to 1, for downloads, streams and disks.
        public var progress: Double?
    }

    public var figures: [Figure] = []
    /// One line: what is going on now, or why there is nothing to show.
    public var activity: String
    public var rows: [Row] = []

    public static let waiting = WidgetContent(activity: "Waiting for the first check")
}

extension InstanceSnapshot {
    public var widget: WidgetContent {
        guard let data else { return WidgetContent(activity: error ?? WidgetContent.waiting.activity) }
        var out = WidgetContent(figures: figures, activity: "")
        func clamped(_ value: Double) -> Double { min(max(value, 0), 1) }
        switch kind {
        case .radarr, .sonarr:
            guard let arr = data.arr else { return .waiting }
            out.activity = arr.queue.first.map { "\($0.title) · \(Int((clamped($0.progress) * 100).rounded()))%" } ?? "Nothing downloading"
            out.rows = arr.queue.map { .init(title: $0.title, detail: $0.timeLeft ?? $0.state, progress: clamped($0.progress)) }
                + arr.health.map { .init(title: $0) }
        case .komodo, .portainer, .docker:
            guard let containers = data.topology?.containers else { return .waiting }
            let running = containers.filter(\.isRunning).sorted { $0.name < $1.name }
            let stopped = containers.filter { !$0.isRunning }.map(\.name).sorted()
            // Portainer and Docker have no tile on the Board, so no figures of their own.
            if kind != .komodo { out.figures = [.count("Running", running.count, of: containers.count), .count("Stopped", stopped.count)] }
            out.activity = containers.isEmpty ? "No containers"
                : stopped.isEmpty ? "All containers are running"
                : stopped.count == 1 ? "\(stopped[0]) is stopped" : "\(stopped.count) containers are stopped"
            out.rows = running.map { .init(title: $0.name, detail: $0.status.isEmpty ? nil : $0.status) }
        case .plex:
            guard let plex = data.plex else { return .waiting }
            out.activity = plex.streams.first.map { "\($0.user) is watching \($0.title)" } ?? "Nobody is watching"
            out.rows = plex.streams.isEmpty
                ? plex.recentlyAdded.map { .init(title: $0.title) }
                : plex.streams.map { .init(title: $0.title, detail: $0.user, progress: clamped($0.progress)) }
        case .seerr:
            guard let seerr = data.seerr else { return .waiting }
            out.activity = seerr.pending.first.map { "\($0.requestedBy) asked for \($0.title)" } ?? "Nothing waiting for approval"
            let pending = Set(seerr.pending.map(\.id))
            out.rows = seerr.pending.map { .init(title: $0.title, detail: $0.requestedBy) }
                + seerr.recent.filter { !pending.contains($0.id) }.map { .init(title: $0.title, detail: $0.state) }
        case .tautulli:
            guard let stats = data.tautulli else { return .waiting }
            out.activity = stats.history.first.map { "\($0.user) played \($0.title)" } ?? "Nothing played yet"
            out.rows = stats.history.map { .init(title: $0.title, detail: $0.user) }
        case .prowlarr:
            guard let prowlarr = data.prowlarr else { return .waiting }
            let failing = prowlarr.indexers.filter { $0.state == .failing }
            out.activity = !prowlarr.indexers.contains { $0.state != .disabled } ? "No indexers enabled"
                : failing.isEmpty ? "All indexers are working"
                : failing.count == 1 ? "\(failing[0].name) is failing" : "\(failing.count) indexers are failing"
            out.rows = failing.map { .init(title: $0.name, detail: "Failing") }
                + prowlarr.indexers.filter { $0.state != .failing }.map { .init(title: $0.name, detail: $0.state == .healthy ? "Healthy" : "Disabled") }
        case .glances:
            guard let load = data.glances else { return .waiting }
            let fullest = load.disks.max { $0.percent < $1.percent }
            out.activity = fullest.map { $0.percent >= 90 ? "\($0.mount) is nearly full" : "No disk is nearly full" } ?? "No disks reported"
            out.rows = load.disks.map { .init(title: $0.mount, detail: "\(Int($0.percent.rounded()))%", progress: clamped($0.percent / 100)) }
        }
        return out
    }
}
