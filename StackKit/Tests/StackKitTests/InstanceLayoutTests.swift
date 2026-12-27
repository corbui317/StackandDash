import Foundation
import Testing
@testable import StackKit

struct InstanceLayoutTests {
    let a = UUID(), b = UUID(), c = UUID()
    var ids: [UUID] { [a, b, c] }

    @Test func unknownInstancesShowInOrderAsMedium() {
        let widgets = InstanceLayout().widgets(ids)
        #expect(widgets.map(\.id) == ids)
        #expect(widgets.allSatisfy { $0.size == .medium })
    }

    @Test func aNewInstanceAppearsLast() {
        var layout = InstanceLayout()
        layout.resize(a, to: .large, in: [a, b])
        #expect(layout.widgets([c, a, b]).map(\.id) == [a, b, c])
        #expect(layout.widgets([c, a, b]).map(\.size) == [.large, .medium, .medium])
    }

    @Test func aRemovedOneStaysOffUntilAddedBack() {
        var layout = InstanceLayout()
        layout.remove(a)
        #expect(layout.widgets(ids).map(\.id) == [b, c])
        #expect(layout.offPage(ids) == [a])
        layout.resize(b, to: .small, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [b, c])
        layout.addBack(a, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [b, c, a])
        #expect(layout.offPage(ids).isEmpty)
    }

    @Test func aDeletedOneLeavesNothingBehind() {
        var layout = InstanceLayout()
        layout.resize(a, to: .small, in: ids)
        layout.remove(b)
        layout.delete(a)
        layout.delete(b)
        #expect(layout.order.map(\.id) == [c])
        #expect(layout.removed.isEmpty)
    }

    @Test func noInstancesWipeNothing() {
        var layout = InstanceLayout()
        layout.resize(a, to: .large, in: ids)
        layout.remove(b)
        let saved = layout
        #expect(layout.widgets([]).isEmpty)
        layout.step(a, by: 1, in: [])
        #expect(layout == saved)
    }

    @Test func movesBeforeAnother() {
        var layout = InstanceLayout()
        layout.move(c, before: a, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [c, a, b])
        layout.move(c, before: nil, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [a, b, c])
    }

    @Test func droppingOnANeighbourSwapsThem() {
        var layout = InstanceLayout()
        layout.move(a, onto: b, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [b, a, c])
        layout.move(c, onto: b, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [c, b, a])
        layout.move(c, onto: a, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [b, a, c])
    }

    @Test func stepsEarlierAndLaterAndStopsAtTheEnds() {
        var layout = InstanceLayout()
        layout.remove(b)
        layout.step(c, by: -1, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [c, a])
        layout.step(c, by: -1, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [c, a])
        layout.step(c, by: 1, in: ids)
        #expect(layout.widgets(ids).map(\.id) == [a, c])
    }

    @Test func layoutIsSavedWithTheBoardChoices() throws {
        var prefs = BoardPrefs()
        prefs.instanceLayout.resize(a, to: .large, in: ids)
        prefs.instanceLayout.remove(b)
        #expect(try JSONDecoder().decode(BoardPrefs.self, from: JSONEncoder().encode(prefs)) == prefs)
    }

    @Test func olderFilesAndUnknownSizesStillLoad() throws {
        let old = try JSONDecoder().decode(BoardPrefs.self, from: Data("{}".utf8))
        #expect(old.instanceLayout == InstanceLayout())
        let json = #"{"instanceLayout":{"order":[{"id":"\#(a)","size":"huge"},{"id":"\#(b)"}]}}"#
        let new = try JSONDecoder().decode(BoardPrefs.self, from: Data(json.utf8))
        #expect(new.instanceLayout.order.map(\.size) == [.medium, .medium])
    }

    @Test func columnsFollowTheWidthInPairsAndAreNeverBelowTwo() {
        #expect(WidgetGrid.columns(width: 0) == 2)
        #expect(WidgetGrid.columns(width: .infinity) == 2)
        #expect(WidgetGrid.columns(width: 478) == 2)
        #expect(WidgetGrid.columns(width: 641) == 2)
        #expect(WidgetGrid.columns(width: 642) == 4)
        #expect(WidgetGrid.columns(width: 969) == 4)
        #expect(WidgetGrid.columns(width: 970) == 6)
        #expect(WidgetGrid.columns(width: 1826) == 10)
    }

    /// Every row above the last one a widget starts in is filled to the right edge.
    @Test(arguments: [440.0, 642, 830, 970, 1300, 1826]) func wideWidgetsLeaveNoStripOnTheRight(width: Double) {
        let columns = WidgetGrid.columns(width: width)
        let sizes = (0..<40).map { $0 % 3 == 0 ? WidgetSize.large : .medium }
        let cells = WidgetGrid.pack(sizes, columns: columns)
        for row in 0..<cells.map(\.row).max()! {
            let filled = cells.filter { $0.row <= row && row < $0.row + $0.size.rows }.map(\.size.columns).reduce(0, +)
            #expect(filled == columns)
        }
    }

    @Test func rowsFollowTheColumnWidthUpToALimit() {
        #expect(WidgetGrid.rowHeight(column: 150) == 150)
        #expect(WidgetGrid.rowHeight(column: 170) == 170)
        #expect(WidgetGrid.rowHeight(column: 313) == 170)
    }

    @Test func laterSmallOnesFillGaps() {
        let cells = WidgetGrid.pack([.small, .large, .medium, .small], columns: 3)
        #expect(cells.map { [$0.column, $0.row] } == [[0, 0], [1, 0], [0, 2], [0, 1]])
    }

    /// Many mixes: nothing overlaps or leaves the grid, and no widget could have gone anywhere earlier.
    @Test(arguments: 2...9) func packingTakesTheFirstPlaceThatFits(columns: Int) {
        var seed: UInt64 = UInt64(columns)
        for _ in 0..<60 {
            seed = seed &* 6364136223846793005 &+ 1
            let sizes = (0..<Int(seed >> 59)).map { i in WidgetSize.allCases[Int((seed >> (i % 50)) % 3)] }
            var taken: Set<[Int]> = []
            let cells = WidgetGrid.pack(sizes, columns: columns)
            #expect(cells.map(\.size) == sizes)
            for cell in cells {
                func covered(_ column: Int, _ row: Int) -> [[Int]] {
                    (0..<cell.size.rows).flatMap { r in (0..<cell.size.columns).map { [column + $0, row + r] } }
                }
                #expect(cell.column >= 0 && cell.column + cell.size.columns <= columns && cell.row >= 0)
                #expect(taken.isDisjoint(with: covered(cell.column, cell.row)))
                for row in 0...cell.row {
                    for column in 0...(columns - cell.size.columns) where row < cell.row || column < cell.column {
                        #expect(!taken.isDisjoint(with: covered(column, row)))
                    }
                }
                taken.formUnion(covered(cell.column, cell.row))
            }
        }
    }
}
