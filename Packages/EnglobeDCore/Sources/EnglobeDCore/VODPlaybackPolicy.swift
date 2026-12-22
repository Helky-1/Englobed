import Foundation

public enum VODPlaybackPolicy {
    public static func resolve(
        isLive: Bool,
        nativeRemoteHLS: Bool,
        startPositionSeconds: Double?,
        preferences: VODPlaybackPreferences
    ) -> VODPlaybackOptions {
        let isNativeVOD = !isLive && !nativeRemoteHLS
        let isResuming = startPositionSeconds.map { $0.isFinite && $0 > 0 } ?? false
        let sharesSourceBytes = isNativeVOD && preferences.sharesSourceBytes
        return VODPlaybackOptions(
            sharesSourceBytes: sharesSourceBytes,
            sourceByteStoreMemoryBytes: sharesSourceBytes
                ? clampedMemoryBytes(preferences.sourceByteStoreMemoryBytes)
                : nil,
            boundsResumedHeadFetch: isNativeVOD && isResuming && preferences.boundsResumedHeadFetch,
            vodStartsPromptly: isNativeVOD && preferences.vodStartsPromptly,
            sourceTailPrefetchBytes: isNativeVOD
                ? clampedTailPrefetchBytes(preferences.sourceTailPrefetchBytes)
                : nil,
            vodSegmentDuration: isNativeVOD
                ? clampedSegmentDuration(preferences.vodSegmentDuration)
                : nil
        )
    }

    private static func clampedMemoryBytes(_ value: Int?) -> Int? {
        guard let value else { return nil }
        return max(4 * 1024 * 1024, value)
    }

    private static func clampedTailPrefetchBytes(_ value: Int?) -> Int? {
        guard let value else { return nil }
        return min(4 * 1024 * 1024, max(64 * 1024, value))
    }

    private static func clampedSegmentDuration(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(4, max(1, value))
    }
}
