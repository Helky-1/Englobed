public enum StreamLanguage: String, CaseIterable, Hashable, Sendable {
    case vff = "VFF"
    case vfq = "VFQ"
    case vf = "VF"
    case multi = "MULTi"
    case vostfr = "VOSTFR"

    public var badge: String { rawValue }
}
