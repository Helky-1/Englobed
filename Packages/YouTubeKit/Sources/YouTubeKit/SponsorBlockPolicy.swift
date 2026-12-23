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

public enum SponsorBlockMode: Equatable, Sendable {
    case off
    case manual
    case automatic
}

public enum SponsorBlockDecision: Equatable, Sendable {
    case none
    case showToast(SponsorBlockSegment)
    case skip(SponsorBlockSegment)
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
        guard mode != .off,
              !isChannelExcluded,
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
                  !excludedCategories.contains(segment.category),
                  position >= segment.start,
                  position < segment.end else { return false }
            if let duration, duration.isFinite, duration > 0 {
                return segment.end < max(0, duration - 2)
            }
            return true
        }.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.end > rhs.end
            }
            return lhs.start < rhs.start
        }.first

        guard let candidate else { return .none }
        return mode == .automatic ? .skip(candidate) : .showToast(candidate)
    }
}
