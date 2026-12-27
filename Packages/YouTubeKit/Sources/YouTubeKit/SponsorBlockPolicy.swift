import Foundation

public enum SponsorBlockCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case sponsor
    case intro
    case outro
    case interaction
    case highlight
    case preview
    case musicOffTopic
    case other

    public var wireValue: String {
        switch self {
        case .highlight: return "poi_highlight"
        case .musicOffTopic: return "music_offtopic"
        default: return rawValue
        }
    }

    public init?(wireValue: String) {
        guard let category = Self.allCases.first(where: {
            $0.wireValue == wireValue || $0.rawValue == wireValue
        }) else { return nil }
        self = category
    }
}

public struct SponsorBlockSegment: Equatable, Sendable {
    public let category: SponsorBlockCategory
    public let start: Double
    public let end: Double

    public init(category: SponsorBlockCategory, start: Double, end: Double) {
        self.category = category
        self.start = start
        self.end = end
    }
}

public enum SponsorBlockMode: String, Codable, CaseIterable, Equatable, Sendable {
    case off
    case manual
    case automatic
}

public struct SponsorBlockSettings: Codable, Equatable, Sendable {
    public var modes: [SponsorBlockCategory: SponsorBlockMode]

    public init(modes: [SponsorBlockCategory: SponsorBlockMode] = [:]) {
        self.modes = modes
    }

    public init(legacySponsorBlockEnabled: Bool) {
        modes = legacySponsorBlockEnabled ? [.sponsor: .automatic] : [:]
    }

    public func mode(for category: SponsorBlockCategory) -> SponsorBlockMode {
        modes[category] ?? .off
    }

    public var enabledCategories: Set<SponsorBlockCategory> {
        Set(modes.compactMap { category, mode in mode == .off ? nil : category })
    }

    public mutating func set(_ mode: SponsorBlockMode, for category: SponsorBlockCategory) {
        if mode == .off {
            modes.removeValue(forKey: category)
        } else {
            modes[category] = mode
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try container.decodeIfPresent([String: String].self, forKey: .modes) ?? [:]
        var decoded: [SponsorBlockCategory: SponsorBlockMode] = [:]
        for (rawCategory, rawMode) in stored {
            guard let category = SponsorBlockCategory(wireValue: rawCategory),
                  let mode = SponsorBlockMode(rawValue: rawMode), mode != .off else { continue }
            decoded[category] = mode
        }
        modes = decoded
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let stored = modes.reduce(into: [String: String]()) { result, pair in
            if pair.value != .off {
                result[pair.key.wireValue] = pair.value.rawValue
            }
        }
        try container.encode(stored, forKey: .modes)
    }

    private enum CodingKeys: String, CodingKey {
        case modes
    }
}

public enum SponsorBlockDecision: Equatable, Sendable {
    case none
    case showToast(SponsorBlockSegment)
    case skip(SponsorBlockSegment)
}

public enum SponsorBlockSkipPolicy: Sendable {
    public static func identifier(for segment: SponsorBlockSegment) -> String {
        "\(segment.category.rawValue):\(segment.start):\(segment.end)"
    }

    @discardableResult
    public static func consume(
        _ segment: SponsorBlockSegment,
        consumed: inout Set<String>
    ) -> Bool {
        consumed.insert(identifier(for: segment)).inserted
    }

    public static func reclaimConsumed(
        position: Double,
        segments: [SponsorBlockSegment],
        consumed: Set<String>
    ) -> Set<String> {
        var reclaimed = consumed
        for segment in segments where position < segment.start {
            reclaimed.remove(identifier(for: segment))
        }
        return reclaimed
    }
}

public enum SponsorBlockPolicy: Sendable {
    public static func evaluate(
        position: Double,
        duration: Double?,
        segments: [SponsorBlockSegment],
        mode: SponsorBlockMode,
        minimumDuration: Double = 0,
        excludedCategories: Set<SponsorBlockCategory> = [],
        isChannelExcluded: Bool = false,
        isSeekInProgress: Bool = false,
        hasJustSeeked: Bool = false
    ) -> SponsorBlockDecision {
        guard mode != .off else { return .none }
        return evaluate(
            position: position,
            duration: duration,
            segments: segments,
            minimumDuration: minimumDuration,
            excludedCategories: excludedCategories,
            isChannelExcluded: isChannelExcluded,
            isSeekInProgress: isSeekInProgress,
            hasJustSeeked: hasJustSeeked,
            modeForCategory: { _ in mode }
        )
    }

    public static func evaluate(
        position: Double,
        duration: Double?,
        segments: [SponsorBlockSegment],
        modes: [SponsorBlockCategory: SponsorBlockMode],
        minimumDuration: Double = 0,
        excludedCategories: Set<SponsorBlockCategory> = [],
        isChannelExcluded: Bool = false,
        isSeekInProgress: Bool = false,
        hasJustSeeked: Bool = false
    ) -> SponsorBlockDecision {
        guard modes.values.contains(where: { $0 != .off }) else { return .none }
        return evaluate(
            position: position,
            duration: duration,
            segments: segments,
            minimumDuration: minimumDuration,
            excludedCategories: excludedCategories,
            isChannelExcluded: isChannelExcluded,
            isSeekInProgress: isSeekInProgress,
            hasJustSeeked: hasJustSeeked,
            modeForCategory: { modes[$0] ?? .off }
        )
    }

    private static func evaluate(
        position: Double,
        duration: Double?,
        segments: [SponsorBlockSegment],
        minimumDuration: Double,
        excludedCategories: Set<SponsorBlockCategory>,
        isChannelExcluded: Bool,
        isSeekInProgress: Bool,
        hasJustSeeked: Bool,
        modeForCategory: (SponsorBlockCategory) -> SponsorBlockMode
    ) -> SponsorBlockDecision {
        guard !isChannelExcluded,
              !isSeekInProgress,
              !hasJustSeeked,
              position.isFinite,
              position >= 0 else { return .none }
        let minimumDuration = minimumDuration.isFinite ? max(0, minimumDuration) : 0
        let candidate = segments.filter { segment in
            guard segment.start.isFinite, segment.end.isFinite,
                  segment.start >= 0,
                  segment.end > segment.start,
                  segment.end - segment.start >= minimumDuration,
                  modeForCategory(segment.category) != .off,
                  !excludedCategories.contains(segment.category),
                  position >= segment.start,
                  position < segment.end else { return false }
            if let duration, duration.isFinite, duration > 0 {
                return segment.end < max(0, duration - 2)
            }
            return true
        }.sorted { lhs, rhs in
            let lhsMode = modeForCategory(lhs.category)
            let rhsMode = modeForCategory(rhs.category)
            if lhsMode != rhsMode {
                if lhsMode == .manual { return true }
                if rhsMode == .manual { return false }
            }
            if lhs.start == rhs.start {
                if lhs.end == rhs.end {
                    return lhs.category.rawValue < rhs.category.rawValue
                }
                return lhs.end > rhs.end
            }
            return lhs.start < rhs.start
        }.first

        guard let candidate else { return .none }
        switch modeForCategory(candidate.category) {
        case .off: return .none
        case .manual: return .showToast(candidate)
        case .automatic: return .skip(candidate)
        }
    }
}
