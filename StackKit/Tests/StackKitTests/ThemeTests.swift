import Foundation
import Testing
@testable import StackKit

struct ThemeTests {
    func decoded(_ json: String) throws -> Theme {
        try JSONDecoder().decode(BoardPrefs.self, from: Data(json.utf8)).theme
    }

    @Test func darkByDefaultAndFromOlderFiles() throws {
        #expect(BoardPrefs().theme == .dark)
        #expect(try decoded("{}") == .dark)
    }

    @Test func anUnknownThemeLoadsAsDark() throws {
        #expect(try decoded(#"{"theme":"sepia"}"#) == .dark)
    }

    @Test func theChosenThemeIsSaved() throws {
        let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        #expect(store.loadTheme() == .dark)
        var prefs = BoardPrefs()
        prefs.theme = .light
        try store.saveBoardPrefs(prefs)
        #expect(try store.loadBoardPrefs() == prefs)
        #expect(store.loadTheme() == .light)
    }
}
