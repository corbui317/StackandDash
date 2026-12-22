import Foundation
import Testing
@testable import StackKit

struct AddPlanTests {
    func draft(_ url: String, kind: AppKind = .radarr, name: String = "radarr", secret: String = "k") -> DraftInstance {
        DraftInstance(instance: Instance(name: name, kind: kind, baseURL: URL(string: url)!), secret: secret)
    }

    func found(_ url: String, name: String = "radarr", secret: String = "k") -> DraftInstance {
        var draft = draft(url, name: name, secret: secret)
        draft.fromContainer = true
        return draft
    }

    func plan(_ drafts: [DraftInstance]) -> AddPlan {
        var plan = AddPlan()
        plan.add(drafts, existing: [])
        return plan
    }

    @Test func foundAppsAreTickedAndReadyToSave() {
        let plan = plan([draft("http://nas.local:7878"), draft("http://nas.local:8989", kind: .sonarr)])
        #expect(plan.picks.map(\.selected) == [true, true])
        #expect(plan.toSave(existing: []).map(\.instance.kind) == [.radarr, .sonarr])
    }

    @Test func aConfiguredAppAtTheSameAddressIsAlreadyAdded() {
        let existing = [radarr(url: "http://NAS.local:7878/")]
        var plan = AddPlan()
        #expect(plan.add([draft("http://nas.local:7878")], existing: existing) == ["radarr"])
        #expect(plan.isAdded(plan.picks[0], existing: existing))
        #expect(plan.toSave(existing: existing).isEmpty)
    }

    /// A found container has no base path, so it must not be taken for a second app.
    @Test func aConfiguredAppBehindABasePathIsAlreadyAdded() {
        let existing = [radarr(url: "http://nas.local:7878/radarr")]
        #expect(plan([found("http://nas.local:7878")]).toSave(existing: existing).isEmpty)
    }

    @Test func aKnownKindAtANewAddressIsANewInstance() {
        let existing = [radarr()]
        let plan = plan([draft("http://nas.local:7879", name: "radarr-4k")])
        #expect(plan.toSave(existing: existing).map(\.instance.name) == ["radarr-4k"])
        #expect(plan.isAnotherInstance(plan.picks[0], existing: existing))
    }

    /// Review bug 3: services added after the wizard opened, or saved by it, must not be saved again.
    @Test func whatIsConfiguredNowIsNeverSavedAgain() {
        let plan = plan([draft("http://nas.local:7878"), draft("http://nas.local:8989", kind: .sonarr)])
        var edited = plan.picks[0].draft.instance
        edited.name = "Renamed in Settings"
        edited.baseURL = URL(string: "http://moved.local:7878")!
        // The first by id (saved, then edited), the second by kind and address (added elsewhere).
        let existing = [edited, Instance(name: "Sonarr", kind: .sonarr, baseURL: URL(string: "http://nas.local:8989")!)]
        #expect(plan.toSave(existing: existing).isEmpty)
        #expect(plan.cards(existing: existing).isEmpty)
    }

    /// Review bug 2: finding the same apps again keeps what the user unticked.
    @Test func findingAgainKeepsAnUntickedAppUnticked() {
        var plan = plan([draft("http://nas.local:7878", secret: "")])
        plan.setSelected(false, plan.picks[0].id)
        let id = plan.picks[0].id
        plan.add([draft("http://nas.local:7878", secret: "k")], existing: [])
        #expect(plan.picks.map(\.id) == [id])
        #expect(plan.picks.map(\.selected) == [false])
        #expect(plan.picks[0].draft.secret == "k")
    }

    @Test func addingByHandTicksItAgain() {
        var plan = plan([draft("http://nas.local:7878")])
        plan.setSelected(false, plan.picks[0].id)
        plan.add([draft("http://nas.local:7878")], existing: [], select: true)
        #expect(plan.picks.map(\.selected) == [true])
    }

    @Test func whatIsTypedByHandReplacesWhatWasFound() {
        var plan = plan([found("http://nas.local:7878", secret: "")])
        let id = plan.picks[0].id
        var typed = draft("https://NAS.local:7878/movies", name: "Films")
        typed.instance.readOnly = true
        typed.instance.mutedAlerts = [.down]
        plan.add([typed], existing: [], byHand: true)
        let saved = plan.toSave(existing: [])
        #expect(saved.map(\.id) == [id])
        #expect(saved.map(\.instance.name) == ["Films"])
        #expect(saved.map(\.instance.readOnly) == [true])
        #expect(saved.map(\.instance.mutedAlerts) == [[.down]])
        #expect(saved.map(\.instance.baseURL) == [typed.instance.baseURL])
        #expect(saved.map(\.secret) == ["k"])
    }

    @Test func addingByHandWithNoKeyKeepsTheKeyAndCertificateAlreadyKnown() {
        var found = draft("https://nas.local:7878", secret: "known")
        found.instance.certPin = "abc"
        var plan = plan([found])
        plan.add([draft("https://nas.local:7878", name: "Films", secret: "")], existing: [], byHand: true)
        #expect(plan.picks.map(\.draft.secret) == ["known"])
        #expect(plan.picks.map(\.draft.instance.certPin) == ["abc"])
    }

    @Test func theSameAppTwiceInOneImportIsKeptOnce() {
        let plan = plan([draft("http://nas.local:7878"), draft("http://NAS.local:7878/", name: "again")])
        #expect(plan.toSave(existing: []).map(\.instance.name) == ["radarr"])
    }

    @Test func appsBehindDifferentBasePathsAreDifferentApps() {
        let plan = plan([draft("http://nas.local/radarr"), draft("http://nas.local/radarr4k")])
        #expect(plan.picks.count == 2)
    }

    @Test(arguments: [("https://media", "https://media/radarr4k"), ("https://media/radarr4k", "https://media")])
    func anAppAtTheRootAndOneBehindAPathAreDifferentApps(configured: String, new: String) {
        let existing = [radarr(url: configured)]
        #expect(plan([draft(new)]).toSave(existing: existing).count == 1)
        #expect(plan([draft(configured), draft(new)]).picks.count == 2)
    }

    @Test func importedPathsStayApartAfterTheContainerWasFound() {
        var plan = plan([found("http://nas.local:7878", secret: "")])
        plan.add([draft("http://nas.local:7878/radarr"), draft("http://nas.local:7878/radarr4k")], existing: [], select: true)
        #expect(plan.picks.map(\.draft.instance.baseURL.path) == ["/radarr", "/radarr4k"])
    }

    @Test func aLaterFindWithNoKeyKeepsTheKeyAlreadyEntered() {
        var plan = plan([draft("http://nas.local:7878", secret: "typed")])
        plan.add([draft("http://nas.local:7878", secret: "")], existing: [])
        #expect(plan.toSave(existing: []).map(\.secret) == ["typed"])
    }

    /// Review bug 6: an app that can't sign in yet is not saved, so it can't be reported as down.
    @Test func anAppThatNeedsAKeyIsNotSavedWithoutOne() {
        let plan = plan([
            draft("http://nas.local:7878", secret: ""),
            draft("http://nas.local:9120", kind: .komodo, secret: "key\n"),
            draft("http://nas.local:2375", kind: .docker, secret: ""),
            draft("http://nas.local:61208", kind: .glances, secret: "\n"),
        ])
        #expect(plan.toSave(existing: []).map(\.instance.kind) == [.docker, .glances])
        #expect(plan.cards(existing: []).count == 4)
    }

    /// Review bug 5: the server the user connected is one of the apps.
    @Test func theConnectedServerIsAddedWithWhatWasEntered() {
        let url = URL(string: "https://nas.local:9443")!
        var plan = AddPlan()
        plan.connected(.portainer, DetectSource.portainer.server(at: url, secret: "ptr", certPin: "abc"),
                       found: [draft("http://nas.local:7878")], existing: [])
        let server = plan.picks[0].draft
        #expect(server.instance.kind == .portainer)
        #expect(server.instance.baseURL == url)
        #expect(server.instance.certPin == "abc")
        #expect(server.secret == "ptr")
        #expect(plan.picks.map(\.selected) == [true, true])
    }

    /// Komodo Core lists its own container. It is the server already entered, not a second one.
    @Test func theDetectedKomodoCoreIsTheConnectedServer() {
        var plan = AddPlan()
        let server = DetectSource.komodo.server(at: URL(string: "https://komodo.example.com")!, secret: "k\ns", certPin: nil)
        plan.connected(.komodo, server, found: [draft("http://nas.local:9120", kind: .komodo, secret: "")], existing: [])
        #expect(plan.toSave(existing: []).map(\.secret) == ["k\ns"])
        #expect(plan.picks.count == 1)
    }

    @Test func theKeyAndTrustedCertificateEnteredForAPickAreSaved() {
        var plan = plan([draft("https://nas.local:7878", secret: "")])
        var edited = plan.picks[0].draft
        edited.secret = "k"
        edited.instance.certPin = "abc"
        plan.update(edited)
        #expect(plan.toSave(existing: []) == [edited])
    }

    @Test func everyAppThatTakesAKeyHasAHintOnWhereToFindIt() {
        #expect(AppKind.allCases.allSatisfy { !$0.keyHint.isEmpty })
    }
}
