import StackKit
import SwiftUI

/// The soft colour that shows through the glass.
struct PageBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        LinearGradient(colors: [.blue.opacity(dark ? 0.30 : 0.32), .purple.opacity(dark ? 0.24 : 0.26), .teal.opacity(dark ? 0.24 : 0.30)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}

extension View {
    /// The pane behind widgets and detail panels. Drawn by hand: native `.glassEffect(.clear)` renders as a flat dark
    /// grey slab in light mode, dimmer than the page behind it, which is the opposite of clear.
    func clearGlass(in shape: some InsettableShape) -> some View { modifier(ClearGlass(shape: shape)) }
}

/// A see-through white sheen with a lit rim and a soft shadow; solid when the user asks for less transparency or more contrast.
private struct ClearGlass<Pane: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: Pane

    func body(content: Content) -> some View {
        content.background {
            if reduceTransparency || contrast == .increased {
                shape.fill(.background)
                shape.strokeBorder(.separator)
            } else {
                let dark = scheme == .dark
                // Only outside the pane, or the shadow would show through it.
                shape.fill(.black)
                    .shadow(color: .black.opacity(dark ? 0.30 : 0.10), radius: 10, y: 4)
                    .mask {
                        ZStack {
                            Rectangle().padding(-30)
                            shape.blendMode(.destinationOut)
                        }
                        .compositingGroup()
                    }
                shape.fill(sheen(dark ? 0.12 : 0.55, dark ? 0.04 : 0.25))
                shape.strokeBorder(sheen(dark ? 0.35 : 0.95, dark ? 0.08 : 0.35), lineWidth: 1)
            }
        }
    }

    private func sheen(_ from: Double, _ to: Double) -> LinearGradient {
        LinearGradient(colors: [.white.opacity(from), .white.opacity(to)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The home page: a glass widget per instance, in the user's sizes and order.
struct InstancesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let instances = Dictionary(model.instances.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let snapshots = Dictionary(model.snapshot.instances.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let tiles = tiles
        ScrollView {
            WidgetGridLayout {
                ForEach(model.widgets) { widget in
                    if let instance = instances[widget.id] {
                        InstanceWidget(instance: instance, snapshot: snapshots[widget.id], tile: tiles[widget.id], size: widget.size)
                            .layoutValue(key: WidgetSizeKey.self, value: widget.size)
                    }
                }
            }
            .animation(.smooth, value: model.widgets)
            .padding(20)
        }
        .overlay {
            if model.widgets.isEmpty {
                ContentUnavailableView("No widgets on this page", systemImage: "rectangle.3.group", description: Text("Press + to put one back."))
            }
        }
        .background { PageBackground() }
    }

    /// The Board's tile for each instance, so that a widget shows the same icon.
    private var tiles: [UUID: Board.Tile] {
        var out: [UUID: Board.Tile] = [:]
        for tile in model.snapshot.board?.sections.flatMap(\.stacks).flatMap(\.tiles) ?? [] {
            for id in tile.cards.compactMap(\.instance) { out[id] = tile }
        }
        return out
    }
}

private struct WidgetSizeKey: LayoutValueKey {
    static let defaultValue = WidgetSize.medium
}

/// Lays widgets out on StackKit's grid: square cells in columns that reach both edges.
struct WidgetGridLayout: Layout {
    var gap: CGFloat = 14

    private func frames(width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let columns = WidgetGrid.columns(width: width, gap: gap)
        let side = max(0, (width - gap * CGFloat(columns - 1)) / CGFloat(columns))
        func length(_ cells: Int) -> CGFloat { CGFloat(cells) * (side + gap) - gap }
        return WidgetGrid.pack(subviews.map { $0[WidgetSizeKey.self] }, columns: columns).map { cell in
            CGRect(x: CGFloat(cell.column) * (side + gap), y: CGFloat(cell.row) * (side + gap),
                   width: length(cell.size.columns), height: length(cell.size.rows))
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposed = proposal.replacingUnspecifiedDimensions().width
        let width = proposed.isFinite ? proposed : 0
        return CGSize(width: width, height: frames(width: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// One instance: its name, a status dot and what StackKit says it should show at this size.
struct InstanceWidget: View {
    @Environment(AppModel.self) private var model
    let instance: Instance
    /// nil until the first check.
    let snapshot: InstanceSnapshot?
    let tile: Board.Tile?
    let size: WidgetSize

    var body: some View {
        let content = snapshot?.widget ?? .waiting
        let color = snapshot?.status.color ?? .gray
        // The page stays mounted when hidden, where it must take neither keyboard focus nor drops.
        let shown = model.navigation.showsInstances
        let shape = RoundedRectangle(cornerRadius: 22)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                icon
                Text(instance.name).font(.headline).lineLimit(1)
                Spacer(minLength: 0)
                Circle().fill(color).frame(width: 9, height: 9)
            }
            VStack(alignment: .leading, spacing: 8) {
                if !content.figures.isEmpty {
                    FigureRow(figures: Array(content.figures.prefix(size == .small ? 1 : 2)))
                }
                if size == .large, !content.rows.isEmpty {
                    WidgetRows(rows: content.rows)
                } else if size != .small || content.figures.isEmpty {
                    Text(content.activity).font(.callout).foregroundStyle(.secondary).lineLimit(content.figures.isEmpty ? 3 : 1)
                }
            }
            // Old data, from before the last check failed.
            .opacity(snapshot?.error == nil || snapshot?.data == nil ? 1 : 0.5)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipShape(shape)
        .clearGlass(in: shape)
        .contentShape(shape)
        .onTapGesture(perform: open)
        .contextMenu { menu }
        .draggable(instance.id.uuidString) { Text(instance.name).font(.headline).padding(10) }
        .dropDestination(for: String.self) { dropped, _ in
            guard model.navigation.showsInstances, let id = dropped.first.flatMap({ UUID(uuidString: $0) }) else { return false }
            model.changeLayout { $0.move(id, onto: instance.id, in: $1) }
            return true
        }
        .focusable(shown)
        .onKeyPress(keys: [.return, .space]) { _ in open(); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([instance.name, snapshot?.status.label ?? "Not checked yet"]
            + content.figures.map { "\($0.label) \($0.text)" } + [content.activity]).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
        .accessibilityActions {
            ForEach(WidgetSize.allCases.filter { $0 != size }, id: \.self) { choice in
                Button("Make \(choice.rawValue.capitalized)") { resize(choice) }
            }
            moveAndRemove
        }
    }

    @ViewBuilder private var menu: some View {
        // Toggles, so the menu ticks the current size.
        ForEach(WidgetSize.allCases, id: \.self) { choice in
            Toggle(choice.rawValue.capitalized, isOn: Binding(get: { choice == size }, set: { _ in resize(choice) }))
        }
        Divider()
        moveAndRemove
    }

    @ViewBuilder private var moveAndRemove: some View {
        Button("Move Earlier") { model.changeLayout { $0.step(instance.id, by: -1, in: $1) } }
            .disabled(model.widgets.first?.id == instance.id)
        Button("Move Later") { model.changeLayout { $0.step(instance.id, by: 1, in: $1) } }
            .disabled(model.widgets.last?.id == instance.id)
        Button("Remove from Page") { model.changeLayout { layout, _ in layout.remove(instance.id) } }
    }

    private func resize(_ size: WidgetSize) {
        model.changeLayout { $0.resize(instance.id, to: size, in: $1) }
    }

    /// Neutral: only the status dot carries status colour.
    @ViewBuilder private var icon: some View {
        if let tile {
            TileIcon(tile: tile, tint: .gray)
        } else {
            TileIcon(id: "app/\(instance.id)", slug: IconName.slug(kind: instance.kind, image: "", name: instance.name),
                     monogram: Board.Tile.monogram(instance.name), tint: .gray)
        }
    }

    private func open() {
        guard let page = SidebarItem(kind: instance.kind) else { return }
        model.navigation.open(page, instance: instance.id)
    }
}

/// As many rows as the height left over holds.
struct WidgetRows: View {
    let rows: [WidgetContent.Row]

    var body: some View {
        ViewThatFits(in: .vertical) {
            // Longest first. No widget is tall enough for more than the cap.
            ForEach((0...min(rows.count, 30)).reversed(), id: \.self) { count in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(rows.prefix(count).enumerated()), id: \.offset) { row($0.element) }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ row: WidgetContent.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(row.title).lineLimit(1)
                Spacer(minLength: 8)
                if let detail = row.detail { Text(detail).foregroundStyle(.secondary).lineLimit(1) }
            }
            .font(.callout)
            if let progress = row.progress { ProgressView(value: progress).controlSize(.small) }
        }
    }
}
