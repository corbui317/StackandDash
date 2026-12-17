import StackKit
import SwiftUI

struct BoardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if let board = model.snapshot.board {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(board.sections) { ServerSectionView(section: $0) }
                }
                .padding(20)
            } else {
                ContentUnavailableView {
                    Label("No servers yet", systemImage: "server.rack")
                } description: {
                    Text("Add a Komodo service in Settings and StacknDash will lay out your servers and stacks here.")
                } actions: {
                    SettingsLink { Text("Open Settings") }
                }
                .padding(.top, 60)
            }
        }
        .background {
            LinearGradient(colors: [.blue.opacity(0.14), .purple.opacity(0.10), .teal.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
    }
}

struct ServerSectionView: View {
    let section: Board.ServerSection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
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
            ForEach(section.stacks) { StackRowView(stack: $0) }
        }
    }
}

struct StackRowView: View {
    let stack: Board.StackRow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(stack.name).font(.headline)
                Spacer()
                Text("\(stack.running) of \(stack.total) running")
                    .foregroundStyle(stack.running == stack.total ? Color.secondary : Color.orange)
                    .font(.subheadline)
            }
            GlassEffectContainer(spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(stack.tiles) { tile in
                        if tile.isApp { DeckTile(tile: tile) } else { BasicTile(tile: tile) }
                    }
                }
            }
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

/// A tile for any container: its name, a monogram and whether it is running.
struct BasicTile: View {
    let tile: Board.Tile

    var body: some View {
        let tint: Color = tile.isRunning ? .green : .gray
        HStack(spacing: 10) {
            MonogramBadge(text: tile.monogram, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(tile.name).font(.headline).lineLimit(1)
                Text(tile.isRunning ? "Running" : "Stopped").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Circle().fill(tint).frame(width: 8, height: 8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(tint.opacity(tile.isRunning ? 0.06 : 0.0)), in: .rect(cornerRadius: 18))
        .opacity(tile.isRunning ? 1 : 0.75)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tile.name), \(tile.isRunning ? "running" : "stopped")")
    }
}
