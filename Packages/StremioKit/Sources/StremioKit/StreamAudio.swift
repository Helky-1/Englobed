public enum StreamAudio: CaseIterable, Hashable, Sendable {
    case atmos
    case trueHD
    case dtsHD
    case ddPlus

    public var badge: String {
        switch self {
        case .atmos: "Atmos"
        case .trueHD: "TrueHD"
        case .dtsHD: "DTS-HD"
        case .ddPlus: "DD+"
        }
    }
}
