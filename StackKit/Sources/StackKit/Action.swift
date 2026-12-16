import Foundation

public enum Action: Hashable, Sendable {
    case searchMissing(id: Int)
    case removeQueueItem(id: Int)
}

public enum ActionResult: Equatable, Sendable {
    case success
    case failure(String)
}
