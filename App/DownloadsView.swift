import StackKit
import SwiftUI

extension Snapshot {
    var arrInstances: [InstanceSnapshot] { instances.filter { $0.kind == .radarr || $0.kind == .sonarr } }
}

/// Shared frame for the merged Radarr/Sonarr pages: a filter in the toolbar, a header for each failing instance, then the rows.
struct MergedList<Rows: View>: View {
    @Environment(AppModel.self) private var model
    @State private var only: UUID?
    @ViewBuilder let rows: (UUID?) -> Rows

    var body: some View {
        let instances = model.snapshot.arrInstances
        let selected = instances.contains { $0.id == only } ? only : nil
        PanelPage {
            if instances.isEmpty {
                Text("Add a Radarr or Sonarr service in Settings.").foregroundStyle(.secondary).glassPanel()
            }
            ForEach(instances.filter { $0.error != nil }) { instance in
                InstanceHeader(instance: instance).font(.headline).glassPanel()
            }
            PageSection { rows(selected) }
        }
        .toolbar {
            if instances.count > 1 {
                Picker("Show", selection: $only) {
                    Text("All services").tag(UUID?.none)
                    ForEach(instances) { Text($0.name).tag(UUID?.some($0.id)) }
                }
            }
        }
    }
}

struct DownloadsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        MergedList { only in
            let queue = model.snapshot.queue(only: only)
            if queue.isEmpty {
                Text("Nothing downloading").foregroundStyle(.secondary)
            }
            ForEach(queue) { QueueRow(entry: $0).opacity($0.instance.error == nil ? 1 : 0.5) }
        }
    }
}

struct CalendarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        MergedList { only in
            let items = model.snapshot.calendar(only: only)
            if items.isEmpty {
                Text("Nothing coming up in the next 30 days").foregroundStyle(.secondary)
            }
            ForEach(items) { CalendarRow(entry: $0).opacity($0.instance.error == nil ? 1 : 0.5) }
        }
    }
}

struct CalendarRow: View {
    let entry: Tagged<CalendarItem>

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(entry.item.title)
                Text("\(entry.item.subtitle) · \(entry.instance.name)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.item.allDay == true
                ? entry.item.day().formatted(date: .abbreviated, time: .omitted)
                : entry.item.date.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(.secondary)
        }
    }
}

/// One Radarr or Sonarr: what is downloading, coming up and missing. Its page greys old data, so the rows don't.
struct ArrInstanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AppPage(kinds: [.radarr, .sonarr], app: "Radarr or Sonarr", data: \.arr) { instance, arr in
            PageSection("Downloads") {
                let queue = model.snapshot.queue(only: instance.id)
                if queue.isEmpty {
                    Text("Nothing downloading").foregroundStyle(.secondary)
                }
                ForEach(queue) { QueueRow(entry: $0) }
            }
            PageSection("Coming up") {
                let coming = model.snapshot.calendar(only: instance.id)
                if coming.isEmpty {
                    Text("Nothing coming up in the next 30 days").foregroundStyle(.secondary)
                }
                ForEach(coming) { CalendarRow(entry: $0) }
            }
            PageSection("Missing & health") {
                MissingAndHealth(instance: instance, arr: arr)
            }
        }
    }
}

struct LibraryHealthView: View {
    var body: some View {
        AppPage(kinds: [.radarr, .sonarr], app: "Radarr or Sonarr", data: \.arr) { instance, arr in
            PageSection { MissingAndHealth(instance: instance, arr: arr) }
        }
    }
}

struct MissingAndHealth: View {
    let instance: InstanceSnapshot
    let arr: ArrData

    var body: some View {
        ForEach(arr.health, id: \.self) { warning in
            Label(warning, systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
        }
        if arr.health.isEmpty && arr.missing.isEmpty {
            Text("No warnings, nothing missing").foregroundStyle(.secondary)
        }
        ForEach(arr.missing) { MissingRow(instance: instance, item: $0) }
    }
}

struct MissingRow: View {
    let instance: InstanceSnapshot
    @Environment(AppModel.self) private var model
    let item: MissingItem

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(item.title)
                Text(item.subtitle.isEmpty ? "Missing" : "Missing · \(item.subtitle)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !model.isReadOnly(instance.id) {
                Button("Search") { model.perform(.searchMissing(id: item.id), on: instance.id) }
            }
        }
    }
}

struct QueueRow: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    let entry: Tagged<QueueItem>

    var body: some View {
        let item = entry.item
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.title).lineLimit(1)
                if item.warning {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                        .accessibilityLabel("Needs attention")
                }
                Spacer()
                Text(item.timeLeft ?? item.state).foregroundStyle(.secondary).monospacedDigit()
                if !model.isReadOnly(entry.instance.id) {
                    Button("Remove", systemImage: "xmark.circle") { confirming = true }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Remove from queue")
                }
            }
            ProgressView(value: min(max(item.progress, 0), 1))
                .accessibilityLabel("\(item.title) progress")
            Text("\(entry.instance.name) · \(item.subtitle)").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .padding(.vertical, 2)
        .confirmationDialog("Remove \(item.title) from the queue?", isPresented: $confirming) {
            Button("Remove", role: .destructive) { model.perform(.removeQueueItem(id: item.id), on: entry.instance.id) }
        } message: {
            Text("\(entry.instance.name) will also remove it from your download client.")
        }
    }
}
