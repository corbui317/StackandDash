import Foundation
import Testing
@testable import StackKit

struct IconTests {
    func store(_ t: FakeTransport) -> IconStore {
        IconStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), transport: t)
    }

    @Test func supportedAppsUseTheirOwnName() {
        #expect(IconName.slug(kind: .radarr, image: "lscr.io/linuxserver/radarr", name: "Movies") == "radarr")
        #expect(IconName.slug(kind: .docker, image: "", name: "Docker") == "docker")
    }

    @Test func otherContainersUseTheirImageNameWhenTheSetHasIt() {
        #expect(IconName.slug(kind: nil, image: "ghcr.io/paperless-ngx/paperless-ngx:2.1", name: "docs") == "paperless-ngx")
        #expect(IconName.slug(kind: nil, image: "docker.io/library/Redis@sha256:abc", name: "cache") == "redis")
        #expect(IconName.slug(kind: nil, image: "", name: "Ghost") == "ghost")
    }

    @Test func unknownNamesGetNoIcon() {
        #expect(IconName.slug(kind: nil, image: "registry.internal.example/acme/secret-tool:1.2", name: "secret-tool") == nil)
        #expect(IconName.slug(kind: nil, image: "", name: "!!") == nil)
    }

    @Test func anIconIsFetchedOnceThenServedFromDisk() async {
        let t = FakeTransport()
        t.on("radarr.png", json: "PNG")
        let s = store(t)
        #expect(await s.icon(slug: "radarr", download: true) == Data("PNG".utf8))
        #expect(await s.icon(slug: "radarr", download: true) == Data("PNG".utf8))
        #expect(t.requests.count == 1)
        #expect(t.requests.first?.url?.host == "cdn.jsdelivr.net")
    }

    @Test func withDownloadsOffNoRequestIsMade() async {
        let t = FakeTransport()
        t.on("radarr.png", json: "PNG")
        #expect(await store(t).icon(slug: "radarr", download: false) == nil)
        #expect(t.requests.isEmpty)
    }

    @Test func aCachedIconStillShowsWithDownloadsOff() async {
        let t = FakeTransport()
        t.on("radarr.png", json: "PNG")
        let s = store(t)
        _ = await s.icon(slug: "radarr", download: true)
        #expect(await s.icon(slug: "radarr", download: false) == Data("PNG".utf8))
    }

    @Test func aMissingIconIsNotAskedForAgain() async {
        let t = FakeTransport()
        let s = store(t)
        #expect(await s.icon(slug: "nothing", download: true) == nil)
        #expect(await s.icon(slug: "nothing", download: true) == nil)
        #expect(t.requests.count == 1)
    }

    @Test func offlineIsRetriedLater() async {
        let t = FakeTransport()
        t.fail(.notConnectedToInternet)
        let s = store(t)
        #expect(await s.icon(slug: "plex", download: true) == nil)
        t.recover()
        t.on("plex.png", json: "PNG")
        #expect(await s.icon(slug: "plex", download: true) == Data("PNG".utf8))
    }

    @Test func replacingOrRemovingACustomIconDeletesTheOldFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = IconStore(directory: dir, transport: FakeTransport())
        func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("icons").path) }
        var chosen: String?
        func replace(_ data: String?, stored: Bool = true) throws {
            try s.replaceCustom(chosen, with: data.map { Data($0.utf8) }) { chosen = $0; return stored }
        }
        try replace("X")
        try replace("Y")
        #expect(try files() == chosen.map { ["\($0).png"] })
        #expect(chosen.flatMap(s.custom) == Data("Y".utf8))
        // A choice that couldn't be stored leaves the old file for the saved one to point at.
        try replace("Z", stored: false)
        #expect(try files().count == 2)
        try replace(nil)
        #expect(try files().count == 1)
    }

    @Test func aCustomIconIsKeptAndPrefsLoadWithoutTheNewFields() throws {
        let s = store(FakeTransport())
        let name = try s.saveCustom(Data("X".utf8))
        #expect(s.custom(name) == Data("X".utf8))
        let old = try JSONDecoder().decode(BoardPrefs.self, from: Data("{}".utf8))
        #expect(old.downloadIcons)
        #expect(old.customIcons.isEmpty)
    }
}
