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
    }
}

struct Entry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
}

/// Reads the snapshot the app last wrote to the App Group. Widgets never contact a server.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: Snapshot()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app asks for a reload when data changes; this is only the fallback.
        completion(Timeline(entries: [current()], policy: .after(.now + 15 * 60)))
    }
    private func current() -> Entry { Entry(date: .now, snapshot: SharedStore.standard().loadSnapshot()) }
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
            }
            Spacer(minLength: 0)
            if snapshot.date != .distantPast {
                Text("As of \(snapshot.date, style: .time)").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
    }
}

private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

private func color(_ instance: InstanceSnapshot) -> Color {
    if instance.isDown { return .red }
    return instance.status == .ok ? .green : .yellow
}

struct HealthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "health", provider: Provider()) { entry in
            ListWidgetView(title: "Health", symbol: "heart", empty: "", snapshot: entry.snapshot,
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
            ListWidgetView(title: "Streams", symbol: "play.tv", empty: "Nobody is watching", snapshot: entry.snapshot,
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
            ListWidgetView(title: "Queue", symbol: "arrow.down.circle", empty: "Nothing downloading", snapshot: entry.snapshot,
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
            ListWidgetView(title: "System load", symbol: "gauge.with.dots.needle.50percent", empty: "Add Glances to see load", snapshot: entry.snapshot,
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
