import Foundation
import Testing
@testable import StackKit

struct SetupStateTests {
    let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

    @Test func setupStatePersists() throws {
        var prefs = BoardPrefs()
        #expect(prefs.setup == nil)
        prefs.setup = .skipped
        try store.saveBoardPrefs(prefs)
        #expect(try store.loadBoardPrefs().setup == .skipped)
    }

    @Test func preferencesSavedBeforeTheWizardStillLoad() throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data(#"{"hiddenTiles":["a"],"downloadIcons":false}"#.utf8).write(to: store.directory.appendingPathComponent("board.json"))
        let prefs = try store.loadBoardPrefs()
        #expect(prefs.hiddenTiles == ["a"])
        #expect(prefs.downloadIcons == false)
        #expect(prefs.setup == nil)
    }

    @Test func wizardOpensOnlyWithNoServicesAndNoSetupState() {
        var prefs = BoardPrefs()
        #expect(prefs.needsSetup(instances: []))
        #expect(!prefs.needsSetup(instances: [radarr()]))
        prefs.setup = .finished
        #expect(!prefs.needsSetup(instances: []))
        prefs.setup = .skipped
        #expect(!prefs.needsSetup(instances: []))
    }
}
