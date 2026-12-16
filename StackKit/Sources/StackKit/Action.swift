import Foundation

public enum Action: Hashable, Sendable {
    case searchMissing(id: Int)
    case removeQueueItem(id: Int)
    case restartStack(id: String)
    case restartContainer(server: String, name: String)
}

public enum ActionResult: Equatable, Sendable {
    case success
    case failure(String)
}
