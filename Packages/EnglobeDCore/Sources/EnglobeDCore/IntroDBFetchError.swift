import Foundation

public enum IntroDBFetchError: Error, Sendable, Equatable {
    case http(status: Int)
    case network
    case decoding
    case cancelled
    case coolingDown
}
