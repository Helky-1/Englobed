import Foundation

enum MusicQueueSection: String, Hashable, Sendable {
    case current
    case upNext
    case history

    func rowID(for queueEntryID: String) -> String {
        "\(rawValue):\(queueEntryID)"
    }
}
