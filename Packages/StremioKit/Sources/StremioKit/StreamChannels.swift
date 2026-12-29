public enum StreamChannels: Int, Comparable, Sendable {
    case unknown = 0
    case p51 = 5
    case p71 = 7

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badge: String? {
        switch self {
        case .unknown: nil
        case .p51: "5.1"
        case .p71: "7.1"
        }
    }
}
