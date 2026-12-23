import Foundation

public enum YouTubeDVRPolicy: Sendable {
    public static func isUsable(_ range: ClosedRange<Double>?) -> Bool {
        guard let range,
              range.lowerBound.isFinite,
              range.upperBound.isFinite else { return false }
        return range.upperBound > range.lowerBound
    }

    public static func seekTarget(
        position: Double,
        offset: Double = 0,
        range: ClosedRange<Double>?
    ) -> Double? {
        guard isUsable(range),
              let range,
              position.isFinite,
              offset.isFinite else { return nil }
        return min(max(position + offset, range.lowerBound), range.upperBound)
    }

    public static func shouldShowReturnToLive(
        behindLiveSeconds: Double,
        isAtLiveEdge: Bool,
        range: ClosedRange<Double>?
    ) -> Bool {
        isUsable(range)
            && behindLiveSeconds.isFinite
            && behindLiveSeconds >= 1
            && !isAtLiveEdge
    }
}
