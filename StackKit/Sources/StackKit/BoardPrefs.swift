import Foundation

/// What the user chose about the board. Lives in the shared App Group; holds no secrets.
public struct BoardPrefs: Codable, Equatable, Sendable {
    /// Deck tile id -> id of the card left on top.
    public var topCard: [String: String] = [:]

    public init() {}

    /// Where the remembered card sits in `cards`; the first card if it is gone.
    public func topIndex(of tile: String, in cards: [Board.Card]) -> Int {
        topCard[tile].flatMap { id in cards.firstIndex { $0.id == id } } ?? 0
    }
}

extension SharedStore {
    public func loadBoardPrefs() -> BoardPrefs {
        (try? JSONDecoder().decode(BoardPrefs.self, from: Data(contentsOf: directory.appendingPathComponent("board.json")))) ?? BoardPrefs()
    }

    public func saveBoardPrefs(_ prefs: BoardPrefs) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(prefs).write(to: directory.appendingPathComponent("board.json"), options: .atomic)
    }
}
