import Foundation
import Testing
@testable import StackKit

struct WizardPlanTests {
    func draft(_ url: String, kind: AppKind = .radarr, name: String = "radarr", secret: String = "") -> DraftInstance {
        DraftInstance(instance: Instance(name: name, kind: kind, baseURL: URL(string: url)!), secret: secret)
    }

    @Test func foundAppsAreTickedAndReadyToSave() {
        var plan = WizardPlan(existing: [])
        plan.add([draft("http://nas.local:7878"), draft("http://nas.local:8989", kind: .sonarr)])
        #expect(plan.picks.allSatisfy { $0.selected && !$0.alreadyAdded })
        #expect(plan.toSave.map(\.instance.kind) == [.radarr, .sonarr])
    }

    @Test func aConfiguredAppAtTheSameAddressIsAlreadyAdded() {
        var plan = WizardPlan(existing: [radarr(url: "http://NAS.local:7878/")])
        #expect(plan.add([draft("http://nas.local:7878")]) == ["radarr"])
        #expect(plan.picks.map(\.alreadyAdded) == [true])
        plan.setSelected(true, plan.picks[0].id)
        #expect(plan.toSave.isEmpty)
    }

    @Test func aKnownKindAtANewAddressIsANewInstance() {
        let mine = radarr()
        var plan = WizardPlan(existing: [mine])
        plan.add([draft("http://nas.local:7879", name: "radarr-4k")])
        #expect(plan.toSave.map(\.instance.name) == ["radarr-4k"])
        #expect(plan.isAnotherInstance(plan.picks[0]))
        #expect(!plan.toSave.contains { $0.id == mine.id })
    }

    @Test func findingTheSameAppTwiceKeepsOnePickAndTakesTheKey() {
        var plan = WizardPlan(existing: [])
        plan.add([draft("http://nas.local:7878")])
        plan.setSelected(false, plan.picks[0].id)
        let id = plan.picks[0].id
        plan.add([draft("http://nas.local:7878", name: "Radarr", secret: "k")])
        #expect(plan.picks.count == 1)
        #expect(plan.toSave.map(\.secret) == ["k"])
        #expect(plan.toSave.map(\.id) == [id])
    }

    @Test func aLaterFindWithNoKeyKeepsTheKeyAlreadyEntered() {
        var plan = WizardPlan(existing: [])
        plan.add([draft("http://nas.local:7878", secret: "typed")])
        plan.add([draft("http://nas.local:7878")])
        #expect(plan.toSave.map(\.secret) == ["typed"])
    }

    @Test func theKeyAndTrustedCertificateEnteredForAPickAreSaved() {
        var plan = WizardPlan(existing: [])
        plan.add([draft("https://nas.local:7878")])
        var edited = plan.picks[0].draft
        edited.secret = "k"
        edited.instance.certPin = "abc"
        plan.update(edited)
        #expect(plan.toSave == [edited])
    }

    @Test func anAppWithoutAKeyIsStillSaved() {
        var plan = WizardPlan(existing: [])
        plan.add([draft("http://nas.local:7878")])
        #expect(plan.toSave.map(\.secret) == [""])
    }

    @Test func everyAppThatTakesAKeyHasAHintOnWhereToFindIt() {
        #expect(AppKind.allCases.allSatisfy { !$0.keyHint.isEmpty })
    }
}
