import Foundation
import Testing
@testable import StackKit

struct TestAnswerTests {
    let tested = radarr(url: "http://nas.local:7878")

    var answer: TestAnswer { TestAnswer(.success, for: tested, secret: "k") }

    @Test func anAnswerStandsWhileWhatItTestedStands() {
        var renamed = tested
        renamed.name = "Films"
        renamed.readOnly = true
        #expect(answer.result(for: renamed, secret: "k") == .success)
    }

    @Test func editingTheKeyAddressOrPinHidesIt() {
        var moved = tested
        moved.baseURL = URL(string: "http://other.local:7878")!
        var pinned = tested
        pinned.certPin = "ab"
        #expect(answer.result(for: tested, secret: "k2") == nil)
        #expect(answer.result(for: moved, secret: "k") == nil)
        #expect(answer.result(for: pinned, secret: "k") == nil)
        // An address that no longer parses is no address at all.
        #expect(answer.result(for: nil, secret: "k") == nil)
    }
}
