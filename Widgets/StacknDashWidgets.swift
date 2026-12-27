import AppIntents
import StackKit
import SwiftUI
import WidgetKit

@main
struct StacknDashWidgets: WidgetBundle {
    var body: some Widget {
        HealthWidget()
        StreamsWidget()
        QueueWidget()
        SystemLoadWidget()
        StackWidget()
    }
}

struct Entry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
    var theme: Theme
}

/// Reads the snapshot the app last wrote to the App Group. Widgets never contact a server.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: Snapshot(), theme: .dark) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        var entry = current()
        // The gallery shows the default look.
        if context.isPreview { entry.theme = .dark }
        completion(entry)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app asks for a reload when data changes; this is only the fallback.
        completion(Timeline(entries: [current()], policy: .after(.now + 15 * 60)))
    }
    private func current() -> Entry {
        let store = SharedStore.standard()
        return Entry(date: .now, snapshot: store.loadSnapshot(), theme: store.loadTheme())
    }
}

struct Line: Identifiable {
    var id: String
    var color: Color?
    var text: String
    var value: String = ""
}

struct ListWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let title: String
    let symbol: String
    let empty: String
    let snapshot: Snapshot
    let theme: Theme
    let lines: [Line]

    var body: some View {
        let limit = family == .systemLarge ? 12 : 4
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if snapshot.instances.isEmpty {
                Text("Open StacknDash to set up").font(.caption)
            } else if lines.isEmpty {
                Text(empty).font(.caption)
            }
            ForEach(lines.prefix(limit)) { line in
                HStack(spacing: 5) {
                    if let color = line.color {
                        Circle().fill(color).frame(width: 7, height: 7)
                    }
                    Text(line.text).lineLimit(1)
                    Spacer(minLength: 2)
                    if family != .systemSmall || line.color == nil {
                        Text(line.value).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).layoutPriority(1)
                    }
                }
                .font(.caption)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.primary.opacity(0.08), in: .capsule)
            }
            Spacer(minLength: 0)
            if snapshot.date != .distantPast {
                Text("As of \(snapshot.date, style: .time)").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Themed(theme: theme))
    }
}

/// The widgets' shared look: the app's theme and soft blend, over a solid base so no wallpaper gets in the way of the text.
/// In full colour the theme wins over the desktop's appearance; the desaturated modes are the system's business.
private struct Themed: ViewModifier {
    @Environment(\.colorScheme) private var system
    @Environment(\.widgetRenderingMode) private var mode
    let theme: Theme

    func body(content: Content) -> some View {
        let scheme = mode == .fullColor ? theme.colorScheme : system
        content
            .environment(\.colorScheme, scheme)
            .containerBackground(for: .widget) {
                PageBackground()
                    .background(Color(white: scheme == .dark ? 0.11 : 0.96))
                    .environment(\.colorScheme, scheme)
            }
    }
}

private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

private func color(_ instance: InstanceSnapshot) -> Color {
    if instance.isDown { return .red }
    return instance.status == .ok ? .green : .yellow
}

private func color(_ health: Health) -> Color {
    switch health {
    case .green: .green
    case .yellow: .yellow
    case .red: .red
    }
}

struct HealthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "health", provider: Provider()) { entry in
            ListWidgetView(title: "Health", symbol: "heart", empty: "", snapshot: entry.snapshot, theme: entry.theme,
                           lines: entry.snapshot.instances.map {
                               Line(id: $0.id.uuidString, color: color($0), text: $0.name, value: $0.isDown ? "Down" : $0.status == .ok ? "OK" : "Check")
                           })
        }
        .configurationDisplayName("Health")
        .description("Status of each of your services.")
        .supportedFamilies(families)
    }
}

struct StreamsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "streams", provider: Provider()) { entry in
            ListWidgetView(title: "Streams", symbol: "play.tv", empty: "Nobody is watching", snapshot: entry.snapshot, theme: entry.theme,
                           lines: entry.snapshot.streams.map { Line(id: $0.id, text: $0.item.title, value: $0.item.user) })
        }
        .configurationDisplayName("Streams")
        .description("Who is watching what on Plex.")
        .supportedFamilies(families)
    }
}

struct QueueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "queue", provider: Provider()) { entry in
            ListWidgetView(title: "Queue", symbol: "arrow.down.circle", empty: "Nothing downloading", snapshot: entry.snapshot, theme: entry.theme,
                           lines: entry.snapshot.queue().map {
                               Line(id: $0.id, text: $0.item.title, value: $0.item.progress.formatted(.percent.precision(.fractionLength(0))))
                           })
        }
        .configurationDisplayName("Queue")
        .description("What Radarr and Sonarr are downloading.")
        .supportedFamilies(families)
    }
}

struct SystemLoadWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "system", provider: Provider()) { entry in
            ListWidgetView(title: "System load", symbol: "gauge.with.dots.needle.50percent", empty: "Add Glances to see load", snapshot: entry.snapshot, theme: entry.theme,
                           lines: entry.snapshot.instances.flatMap { instance -> [Line] in
                               guard let load = instance.data?.glances else { return [] }
                               let id = instance.id.uuidString
                               return [Line(id: id + "cpu", text: "\(instance.name) CPU", value: "\(Int(load.cpu.rounded()))%"),
                                       Line(id: id + "mem", text: "\(instance.name) memory", value: "\(Int(load.memory.rounded()))%")]
                           })
        }
        .configurationDisplayName("System load")
        .description("CPU and memory from Glances.")
        .supportedFamilies(families)
    }
}


// MARK: Stack widget

struct StackEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Stack"
    static let defaultQuery = StackQuery()
    var id: String
    var name: String
    var server: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(server)") }
}

/// Lists the stacks in the shared snapshot. Never talks to a server.
struct StackQuery: EntityQuery {
    private func all() -> [StackEntity] {
        (SharedStore.standard().loadSnapshot().board?.stacks ?? []).map { StackEntity(id: $0.stack.id, name: $0.stack.name, server: $0.server) }
    }
    func entities(for identifiers: [String]) async throws -> [StackEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [StackEntity] { all() }
    func defaultResult() async -> StackEntity? { all().first }
}

struct ChooseStack: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Stack"
    static let description = IntentDescription("The stack to show.")
    @Parameter(title: "Stack") var stack: StackEntity?
}

struct StackEntry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
    var stackID: String?
    var theme: Theme
}

struct StackProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StackEntry { StackEntry(date: .now, snapshot: Snapshot(), stackID: nil, theme: .dark) }
    func snapshot(for configuration: ChooseStack, in context: Context) async -> StackEntry {
        var out = entry(configuration)
        if context.isPreview { out.theme = .dark }
        return out
    }
    func timeline(for configuration: ChooseStack, in context: Context) async -> Timeline<StackEntry> {
        Timeline(entries: [entry(configuration)], policy: .after(.now + 15 * 60))
    }
    private func entry(_ c: ChooseStack) -> StackEntry {
        let store = SharedStore.standard()
        return StackEntry(date: .now, snapshot: store.loadSnapshot(), stackID: c.stack?.id, theme: store.loadTheme())
    }
}

struct StackWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StackEntry

    var body: some View {
        let stack = entry.stackID.flatMap { entry.snapshot.board?.stack(id: $0) }
        VStack(alignment: .leading, spacing: 6) {
            if let stack {
                HStack {
                    Label(stack.name, systemImage: "square.stack.3d.up").font(.caption.weight(.semibold))
                    Spacer()
                    Text("\(stack.running)/\(stack.total)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(stack.running == stack.total ? Color.secondary : Color.orange)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 6)], spacing: 6) {
                    ForEach(stack.tiles.prefix(family == .systemSmall ? 4 : family == .systemMedium ? 6 : 16)) { tile in
                        HStack(spacing: 5) {
                            Circle().fill(color(tile.health)).frame(width: 7, height: 7)
                            Text(tile.name).lineLimit(1).font(.caption2)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(.primary.opacity(0.08), in: .capsule)
                    }
                }
            } else {
                Text(entry.snapshot.instances.isEmpty ? "Open StacknDash to set up" : "Edit the widget to choose a stack").font(.caption)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Themed(theme: entry.theme))
    }
}

struct StackWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "stack", intent: ChooseStack.self, provider: StackProvider()) { StackWidgetView(entry: $0) }
            .configurationDisplayName("Stack")
            .description("The containers of one stack, with a dot for each that is up or down.")
            .supportedFamilies(families)
    }
}
