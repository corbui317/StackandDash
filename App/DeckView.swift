import AppKit
import StackKit
import SwiftUI

/// A configured app on the board. With several instances it is a deck: "All" on top, edges of the others peeking out,
/// flipped with a sideways swipe or the scroll wheel while the pointer is over it.
struct DeckTile: View {
    @Environment(AppModel.self) private var model
    let tile: Board.Tile
    @State private var flipper = ScrollFlipper()
    @State private var forward = true

    private var cards: [Board.Card] { tile.deck }
    private var index: Int { min(model.boardPrefs.topIndex(of: tile.id, in: cards), cards.count - 1) }
    private var peeks: Int { min(cards.count - 1, 2) }

    var body: some View {
        let card = cards[index]
        let shape = RoundedRectangle(cornerRadius: 22)
        ZStack {
            CardFace(tile: tile, card: card, dots: cards.count > 1 ? (cards, index) : nil)
                .id(card.id)
                .onTapGesture { open(card) }
                .accessibilityAddTraits(.isButton)
                .transition(.push(from: forward ? .trailing : .leading))
        }
        .clipShape(shape)
        .clearGlass(in: shape)
        .background { edges(shape) }
        .padding(.bottom, CGFloat(peeks) * 8)
        .overlay(alignment: .topTrailing) {
            // A problem on a card that isn't on top must still show.
            if tile.anyProblem {
                Circle().fill(.red).frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
                    .offset(x: 4, y: -4)
                    .accessibilityLabel("An instance is down")
            }
        }
        .onHover { inside in
            // A single instance has nothing to flip, so the wheel must keep scrolling the board.
            if inside, cards.count > 1, model.navigation.showsBoard {
                flipper.start(canFlip: { [self] step in cards.indices.contains(index + step) }, flip: { [self] step in flip(step) })
            } else { flipper.stop() }
        }
        .onDisappear { flipper.stop() }
        // The board stays mounted when hidden, so the pointer never "leaves": stop flipping, or what covers it can't scroll.
        .onChange(of: model.navigation.showsBoard) { _, shown in if !shown { flipper.stop() } }
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            flip(direction == .increment ? 1 : -1)
        }
    }

    /// The other cards peeking out below. Cut away behind the front card, which is clear and would show them.
    private func edges(_ shape: RoundedRectangle) -> some View {
        ZStack {
            ForEach((0..<peeks).reversed(), id: \.self) { i in
                // Primary, so the edges are light on dark and dark on light.
                shape.fill(.primary.opacity(0.08)).overlay(shape.strokeBorder(.primary.opacity(0.22)))
                    .scaleEffect(x: 1 - CGFloat(i + 1) * 0.045)
                    .offset(y: CGFloat(i + 1) * 8)
            }
        }
        .mask {
            ZStack {
                Rectangle().padding(-30)
                shape.blendMode(.destinationOut)
            }
            .compositingGroup()
        }
        .accessibilityHidden(true)
    }

    private func open(_ card: Board.Card) {
        // A deleted instance's card stays until the next refresh.
        guard let page = SidebarItem(kind: tile.kind),
              card.instance.map({ id in model.instances.contains { $0.id == id } }) ?? true else { return }
        model.navigation.open(page, instance: card.instance)
    }

    private func flip(_ step: Int) {
        let next = index + step
        guard cards.indices.contains(next) else { return }
        forward = step > 0
        withAnimation(.smooth(duration: 0.3)) { model.setTopCard(cards[next].id, on: tile.id) }
    }
}

/// One card: the instance's name, health and key numbers.
struct CardFace: View {
    let tile: Board.Tile
    let card: Board.Card
    var dots: (cards: [Board.Card], index: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if card.id == "all" {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.headline).foregroundStyle(card.status.color)
                        .frame(width: 38, height: 38).background(card.status.color.opacity(0.18), in: .circle)
                        .accessibilityHidden(true)
                } else {
                    TileIcon(tile: tile, tint: card.status.color)
                }
                Text(card.name).font(.headline).lineLimit(1)
                Spacer(minLength: 0)
                Circle().fill(card.status.color).frame(width: 9, height: 9)
            }
            if card.figures.isEmpty {
                Text(card.error ?? card.status.label).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            } else {
                FigureRow(figures: card.figures)
                .opacity(card.error == nil ? 1 : 0.5)
            }
            if let dots {
                HStack(spacing: 5) {
                    ForEach(Array(dots.cards.enumerated()), id: \.element.id) { i, c in
                        Circle()
                            .fill(c.isDown ? Color.red : Color.primary.opacity(i == dots.index ? 0.8 : 0.25))
                            .frame(width: 6, height: 6)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(dots.map { "\(card.name), card \($0.index + 1) of \($0.cards.count), \(card.status.label)" } ?? "\(card.name), \(card.status.label)")
    }
}

/// Key numbers side by side, each over its label.
struct FigureRow: View {
    let figures: [Figure]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 22) {
            ForEach(figures, id: \.label) { figure in
                VStack(alignment: .leading, spacing: 1) {
                    Text(figure.text).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Text(figure.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

/// Turns horizontal trackpad swipes and mouse-wheel ticks over a view into card flips.
/// Event monitors are called on the main thread, which is the only place this is used.
final class ScrollFlipper: @unchecked Sendable {
    private var monitor: Any?
    private var accumulated: CGFloat = 0
    private var fired = false
    private var horizontal = false
    private var lastTick = Date.distantPast

    /// `canFlip` says whether a step stays inside the deck; events that couldn't flip anything go to the board.
    func start(canFlip: @escaping @MainActor (Int) -> Bool, flip: @escaping @MainActor (Int) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [self] event in
            let (consume, step) = decide(event, canFlip: { step in MainActor.assumeIsolated { canFlip(step) } })
            if let step { MainActor.assumeIsolated { flip(step) } }
            return consume ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        accumulated = 0
        fired = false
        horizontal = false
    }

    /// Whether the board should not see this event, and which way to flip, if at all.
    func decide(_ event: NSEvent, canFlip: (Int) -> Bool) -> (consume: Bool, step: Int?) {
        if event.hasPreciseScrollingDeltas {
            // Trackpad: only sideways swipes flip, so vertical scrolling still moves the board.
            if event.momentumPhase != [] {
                // The coast after a swipe belongs to that swipe: eat it, flip nothing, and forget it at the end.
                let consume = horizontal
                if event.momentumPhase == .ended || event.momentumPhase == .cancelled { accumulated = 0; fired = false; horizontal = false }
                return (consume, nil)
            }
            if event.phase == .began {
                accumulated = 0
                fired = false
                horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            }
            guard horizontal else { return (false, nil) }
            accumulated += event.scrollingDeltaX
            var step: Int?
            if !fired && abs(accumulated) > 40 {
                let wanted = accumulated < 0 ? 1 : -1
                step = canFlip(wanted) ? wanted : nil
                fired = true
            }
            if event.phase == .ended || event.phase == .cancelled { accumulated = 0; fired = false }
            return (true, step)
        }
        // Mouse wheel: one flip per notch, a little throttled. Past the ends of the deck the wheel scrolls the board.
        let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        guard delta != 0 else { return (false, nil) }
        let wanted = delta < 0 ? 1 : -1
        guard canFlip(wanted) else { return (false, nil) }
        guard Date().timeIntervalSince(lastTick) > 0.12 else { return (true, nil) }
        lastTick = Date()
        return (true, wanted)
    }
}
