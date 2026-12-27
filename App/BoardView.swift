import AppKit
import StackKit
import SwiftUI

struct BoardView: View {
    @Environment(AppModel.self) private var model
    @State private var adding: DraftReview?

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            if let board = model.snapshot.board {
                let shown = board.filtered(model.boardPrefs, model.filter)
                // Sections and stacks are direct children of the lazy stack, so a scroll target is always one of its rows.
                LazyVStack(alignment: .leading, spacing: 14) {
                    if !model.suggestions.isEmpty { SuggestionsView(adding: $adding) }
                    ForEach(shown.sections) { section in
                        ServerHeaderView(section: section).id(section.id).padding(.top, 14)
                        if !model.boardPrefs.collapsed.contains(section.id) {
                            ForEach(section.stacks) { StackRowView(stack: $0).id($0.id) }
                        }
                    }
                    if shown.sections.isEmpty {
                        ContentUnavailableView(model.filter == .problems ? "All is well" : "Nothing here", systemImage: model.filter == .problems ? "checkmark.circle" : "eye.slash")
                    }
                }
                .padding(20)
            } else {
                let silent = model.snapshot.unansweredSources
                ContentUnavailableView {
                    Label(silent.isEmpty ? "No servers yet" : "Couldn't read your servers", systemImage: silent.isEmpty ? "server.rack" : "exclamationmark.triangle")
                } description: {
                    Text(silent.isEmpty ? "Add a Komodo, Portainer or Docker Engine service in Settings and StacknDash will lay out your servers and stacks here."
                         : silent.map { "\($0.name): \($0.error ?? "")" }.joined(separator: "\n"))
                } actions: {
                    SettingsLink { Text("Open Settings") }
                }
                .padding(.top, 60)
            }
        }
        .sheet(item: $adding) { DraftReviewSheet(review: $0) }
        .onChange(of: model.navigation.scrollTarget) { _, target in
            guard let target else { return }
            model.navigation.scrolled()
            model.reveal(target)
            // Let the rows that just opened lay out before scrolling to one.
            Task {
                try? await Task.sleep(for: .milliseconds(80))
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        }
        .background { PageBackground() }
    }
}

struct ServerHeaderView: View {
    @Environment(AppModel.self) private var model
    let section: Board.ServerSection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CollapseButton(id: section.id, name: section.name)
                Image(systemName: section.online ? "server.rack" : "exclamationmark.triangle.fill")
                    .foregroundStyle(section.online ? Color.secondary : Color.red)
                    .accessibilityHidden(true)
                Text(section.name).font(.title2.weight(.semibold))
                if let host = section.host { Text(host).foregroundStyle(.secondary) }
                Spacer()
                Text(section.online ? "\(section.running) of \(section.total) running" : "Server offline")
                    .foregroundStyle(section.online ? Color.secondary : Color.red)
            }
            if section.stacks.isEmpty {
                Text("No containers").foregroundStyle(.secondary)
            }
        }
    }
}

struct CollapseButton: View {
    @Environment(AppModel.self) private var model
    let id: String
    let name: String

    var body: some View {
        let collapsed = model.boardPrefs.collapsed.contains(id)
        Button { model.toggle(\.collapsed, id) } label: {
            Image(systemName: "chevron.right").rotationEffect(.degrees(collapsed ? 0 : 90)).frame(width: 14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(collapsed ? "Expand \(name)" : "Collapse \(name)")
    }
}

struct StackRowView: View {
    @Environment(AppModel.self) private var model
    @State private var restarting: (name: String, target: Board.RestartTarget)?
    @State private var iconFor: String?
    let stack: Board.StackRow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                CollapseButton(id: stack.id, name: stack.name)
                Text(stack.name).font(.headline)
                Spacer()
                if stack.hasInfrastructure {
                    Toggle("Show infrastructure", isOn: Binding(
                        get: { model.boardPrefs.showInfrastructure.contains(stack.id) },
                        set: { _ in model.toggle(\.showInfrastructure, stack.id) }))
                        .toggleStyle(.switch).controlSize(.mini).font(.caption)
                }
                Text("\(stack.running) of \(stack.total) running")
                    .foregroundStyle(stack.running == stack.total ? Color.secondary : Color.orange)
                    .font(.subheadline)
            }
            if !model.boardPrefs.collapsed.contains(stack.id) {
                GlassEffectContainer(spacing: 12) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(stack.tiles) { tile in
                            Group { if tile.isApp { DeckTile(tile: tile) } else { BasicTile(tile: tile) } }
                                .contextMenu {
                                    let hidden = model.boardPrefs.hiddenTiles.contains(tile.id)
                                    Button(hidden ? "Show" : "Hide", systemImage: hidden ? "eye" : "eye.slash") { model.toggle(\.hiddenTiles, tile.id) }
                                    Button("Choose icon…", systemImage: "photo") { iconFor = tile.id }
                                    if model.boardPrefs.customIcons[tile.id] != nil {
                                        Button("Remove custom icon", systemImage: "photo.badge.minus") { model.clearCustomIcon(for: tile.id) }
                                    }
                                    if !tile.isApp, let target = tile.restart, !model.isReadOnly(target.instance) {
                                        Button("Restart…", systemImage: "arrow.clockwise") { restarting = (tile.name, target) }
                                    }
                                }
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: Binding(get: { iconFor != nil }, set: { if !$0 { iconFor = nil } }), allowedContentTypes: [.image]) { picked in
            guard let tile = iconFor, let url = try? picked.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), NSImage(data: data) != nil { model.setCustomIcon(data, for: tile) }
            else { model.actionError = "That file is not an image." }
        }
        .confirmationDialog("Restart \(restarting?.name ?? "")?", isPresented: Binding(get: { restarting != nil }, set: { if !$0 { restarting = nil } }), titleVisibility: .visible) {
            Button("Restart", role: .destructive) {
                if let target = restarting?.target { model.perform(target.action, on: target.instance) }
                restarting = nil
            }
        } message: {
            Text("Komodo will restart this container. It is briefly unavailable.")
        }
    }
}

struct MonogramBadge: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.headline.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 38, height: 38)
            .background(tint.opacity(0.18), in: .circle)
            .accessibilityHidden(true)
    }
}

/// A tile's icon: the one the user picked, else the app's from dashboard-icons, else its letters on a tinted disc.
struct TileIcon: View {
    @Environment(AppModel.self) private var model
    /// The Board tile's id, which a picked icon is saved under.
    let id: String
    let slug: String?
    let monogram: String
    let tint: Color
    @State private var image: NSImage?

    init(id: String, slug: String?, monogram: String, tint: Color) {
        (self.id, self.slug, self.monogram, self.tint) = (id, slug, monogram, tint)
    }

    init(tile: Board.Tile, tint: Color) {
        self.init(id: tile.id, slug: IconName.slug(kind: tile.kind, image: tile.image, name: tile.name), monogram: tile.monogram, tint: tint)
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit().padding(4)
                    .frame(width: 38, height: 38)
                    .background(tint.opacity(0.10), in: .rect(cornerRadius: 10))
                    .accessibilityHidden(true)
            } else {
                MonogramBadge(text: monogram, tint: tint)
            }
        }
        .task(id: "\(model.boardPrefs.customIcons[id] ?? slug ?? "")-\(model.boardPrefs.downloadIcons)") {
            if let name = model.boardPrefs.customIcons[id] {
                image = model.icons.custom(name).flatMap(NSImage.init(data:))
            } else if let slug {
                image = await model.icons.icon(slug: slug, download: model.boardPrefs.downloadIcons).flatMap(NSImage.init(data:))
            } else {
                image = nil
            }
        }
    }
}

/// A tile for any container: its name, a monogram and whether it is running.
struct BasicTile: View {
    let tile: Board.Tile

    var body: some View {
        // Running on an offline server is only what it last said, so it isn't shown as healthy.
        let up = tile.health == .green
        let tint: Color = up ? .green : .gray
        HStack(spacing: 10) {
            TileIcon(tile: tile, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(tile.name).font(.headline).lineLimit(1)
                Text(up ? "Running" : tile.isRunning ? "Server offline" : "Stopped").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Circle().fill(tint).frame(width: 8, height: 8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(tint.opacity(up ? 0.06 : 0.0)), in: .rect(cornerRadius: 18))
        .opacity(up ? 1 : 0.75)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tile.name), \(up ? "running" : tile.isRunning ? "server offline" : "stopped")")
    }
}

/// Apps found on a server that StacknDash isn't watching yet.
struct SuggestionsView: View {
    @Environment(AppModel.self) private var model
    @Binding var adding: DraftReview?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Found on your servers", systemImage: "sparkle.magnifyingglass").font(.headline)
            ForEach(model.suggestions) { suggestion in
                HStack {
                    Text("\(suggestion.draft.instance.name) on \(suggestion.server)")
                    Text(suggestion.draft.instance.kind.displayName).foregroundStyle(.secondary)
                    Spacer()
                    Button("Add") { adding = DraftReview(drafts: [suggestion.draft]) }
                    Button("Dismiss") { model.dismiss(suggestion) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(.blue.opacity(0.08)), in: .rect(cornerRadius: 18))
    }
}
