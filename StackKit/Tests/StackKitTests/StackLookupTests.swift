import Foundation
import Testing
@testable import StackKit

struct StackLookupTests {
    @Test func widgetsCanListAndFindStacks() async {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"a","image":"ghost:5","state":"running","labels":{"com.docker.compose.project":"blog"}},{"server_id":"s","name":"b","image":"ghost:5","state":"exited","labels":{"com.docker.compose.project":"blog"}}]"#)
        let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
        let board = await Engine(transport: t).refresh([core], secrets: [:]).snapshot.board!
        let listed = board.stacks.filter { $0.stack.name == "blog" }
        #expect(listed.map(\.server) == ["box"])
        let stack = board.stack(id: listed[0].stack.id)
        #expect(stack?.tiles.map(\.isRunning) == [true, false])
        #expect(board.stack(id: "nope") == nil)
    }
}
