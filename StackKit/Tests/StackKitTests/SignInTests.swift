import Testing
@testable import StackKit

struct SignInTests {
    @Test func eachAppAsksForWhatItsFormsShow() {
        let labels = AppKind.allCases.map { $0.signInFields.map(\.label) }
        #expect(labels == [["API key"], ["API key"], ["API key"], ["API key", "API secret"], ["Plex token"], ["API key"], ["API key"],
                           ["Username (optional)", "Password (optional)"], ["Access token"], []])
        #expect(AppKind.glances.signInFields.map(\.hidden) == [false, true])
        #expect(AppKind.glances.signInFields.map(\.required) == [false, false])
        #expect(AppKind.komodo.signInFields.map(\.required) == [true, true])
    }

    /// The right-hand sides are what earlier versions put in the Keychain.
    @Test(arguments: [
        (AppKind.radarr, ["abc"], "abc"),
        (.komodo, ["k", "s"], "k\ns"),
        (.komodo, ["k", ""], "k\n"),
        (.glances, ["me", "pw"], "me\npw"),
        (.glances, ["", "pw"], "\npw"),
        (.docker, [], ""),
    ]) func savedSecretsSplitIntoFieldsAndJoinBack(kind: AppKind, values: [String], stored: String) {
        #expect(kind.split(stored) == values)
        #expect(kind.join(values) == stored)
    }

    @Test func aSecretWithPartsMissingStillFillsEveryField() {
        #expect(AppKind.komodo.split("") == ["", ""])
        #expect(AppKind.glances.split("me") == ["me", ""])
        #expect(AppKind.plex.split("") == [""])
    }

    @Test func aPastedLineBreakCannotShiftAValueIntoTheNextField() {
        #expect(AppKind.komodo.join(["k\n", "s"]) == "k\ns")
    }

    @Test func onlyRequiredFieldsAreNeededToSignIn() {
        #expect(AppKind.glances.canSignIn(with: ""))
        #expect(AppKind.docker.canSignIn(with: ""))
        #expect(!AppKind.komodo.canSignIn(with: "\ns"))
        #expect(!AppKind.radarr.canSignIn(with: " "))
        #expect(AppKind.komodo.canSignIn(with: "k\ns"))
    }
}
