import Foundation
import Testing
@testable import StackKit

struct HomepageImportTests {
    let result = try! HomepageImport.parse(String(decoding: fixture("homepage-services.yaml"), as: UTF8.self))

    @Test func supportedAppsBecomeDrafts() {
        #expect(result.drafts.map(\.instance.name) == ["Movies", "Requests", "Komodo", "Server"])
        #expect(result.drafts.map(\.instance.kind) == [.radarr, .seerr, .komodo, .glances])
        #expect(result.drafts[0].instance.baseURL.absoluteString == "http://192.168.1.10:7878")
    }

    @Test func keysComeAcrossInTheShapeTheKeychainExpects() {
        #expect(result.drafts.map(\.secret) == ["scrubbed-radarr", "", "scrubbed-key\nscrubbed-secret", "me\nscrubbed-pw"])
    }

    @Test func unsupportedEntriesAreListed() {
        #expect(result.skipped == ["Books (audiobookshelf)", "Router (no widget)"])
    }

    @Test func invalidYAMLThrows() {
        #expect(throws: (any Error).self) { try HomepageImport.parse("- [unclosed") }
    }

    @Test func aFileThatIsNotAServiceListThrows() {
        #expect(throws: (any Error).self) { try HomepageImport.parse("title: hello") }
    }
}
