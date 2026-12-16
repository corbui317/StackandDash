import Foundation
import Testing
@testable import StackKit

struct PlexTests {
    let i = Instance(name: "Plex", kind: .plex, baseURL: URL(string: "http://nas.local:32400")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("/status/sessions", fixture: "plex-sessions.json")
        t.on("/library/sections", fixture: "plex-sections.json")
        t.on("/library/recentlyAdded", fixture: "plex-recent.json")
        return t
    }()
    func refresh() async -> InstanceSnapshot {
        await Engine(transport: t).refresh([i], secrets: [i.id: "tok"]).snapshot.instances[0]
    }

    @Test func streams() async {
        let s = await refresh().data?.plex?.streams
        #expect(s == [PlexData.Stream(id: "sess-abc", user: "alex", title: "Pioneer One · Earthfall", quality: "1080p · Transcoding", progress: 0.25)])
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-Plex-Token") == "tok" && $0.url?.query?.contains("tok") != true })
    }

    @Test func noStreamsWhenNobodyIsWatching() async {
        t.on("/status/sessions", json: #"{"MediaContainer":{"size":0}}"#)
        #expect(await refresh().data?.plex?.streams == [])
    }

    @Test func librariesAndRecentlyAdded() async {
        let p = await refresh().data?.plex
        #expect(p?.libraries.map(\.title) == ["Movies", "TV Shows"])
        #expect(p?.recentlyAdded.map(\.title) == ["Sintel", "Pioneer One · Season 1"])
    }

    @Test func authFailure() async {
        t.on("http", status: 401, json: "")
        #expect(await refresh().status == .authFailed)
    }

    @Test func malformed() async {
        t.on("/library/sections", json: "nope")
        #expect(await refresh().status == .unreachable)
    }

    @Test func scanLibrary() async {
        t.on("/refresh", json: "")
        #expect(await Engine(transport: t).perform(.scanLibrary(key: "2"), on: i, secret: "tok") == .success)
        #expect(t.requests[0].url?.path == "/library/sections/2/refresh")
    }

    @Test func stopStream() async {
        t.on("/terminate", json: "")
        #expect(await Engine(transport: t).perform(.stopStream(sessionID: "sess-abc"), on: i, secret: "tok") == .success)
        #expect(t.requests[0].url?.path == "/status/sessions/terminate")
        #expect(t.requests[0].url?.query?.contains("sessionId=sess-abc") == true)
    }

    @Test func readOnlyRefuses() async {
        var ro = i
        ro.readOnly = true
        _ = await Engine(transport: t).perform(.stopStream(sessionID: "x"), on: ro, secret: "tok")
        #expect(t.requests.isEmpty)
    }
}
