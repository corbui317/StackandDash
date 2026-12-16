import Foundation

public enum Action: Hashable, Sendable {
    case searchMissing(id: Int)
    case removeQueueItem(id: Int)
    case restartStack(id: String)
    case restartContainer(server: String, name: String)
    case scanLibrary(key: String)
    case stopStream(sessionID: String)
    case approveRequest(id: Int)
    case declineRequest(id: Int)
}

public enum ActionResult: Equatable, Sendable {
    case success
    case failure(String)
}
