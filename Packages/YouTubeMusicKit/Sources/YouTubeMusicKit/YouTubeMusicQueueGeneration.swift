import Foundation

public struct YouTubeMusicQueueGeneration: Sendable {
    private var value: UInt64 = 0

    public init() {}

    public mutating func next() -> UInt64 {
        value &+= 1
        return value
    }

    public func accepts(_ token: UInt64, isCancelled: Bool) -> Bool {
        !isCancelled && token != 0 && token == value
    }
}
