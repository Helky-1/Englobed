import AetherEngineFeatures
import EnglobeDCore
import Foundation

extension PlayerModel {
    func applyVODOptions(to options: inout LoadOptions) {
        let custom = Preferences.dictionary(.englobedPrefsCustom) as? [String: String] ?? [:]
        let preferences = VODPlaybackPreferences(
            sharesSourceBytes: Self.flag("vod.sharesSourceBytes", custom: custom),
            sourceByteStoreMemoryBytes: Self.integer("vod.sourceByteStoreMemoryBytes", custom: custom),
            boundsResumedHeadFetch: Self.flag("vod.boundsResumedHeadFetch", custom: custom),
            vodStartsPromptly: Self.flag("vod.startsPromptly", custom: custom),
            sourceTailPrefetchBytes: Self.integer("vod.sourceTailPrefetchBytes", custom: custom),
            vodSegmentDuration: Self.double("vod.segmentDurationSeconds", custom: custom)
        )
        let resolved = VODPlaybackPolicy.resolve(
            isLive: isLive,
            nativeRemoteHLS: options.nativeRemoteHLS,
            startPositionSeconds: request.startMs.map { $0 / 1000 },
            preferences: preferences
        )
        options.sharesSourceBytes = resolved.sharesSourceBytes
        options.sourceByteStoreMemoryBytes = resolved.sourceByteStoreMemoryBytes
        options.boundsResumedHeadFetch = resolved.boundsResumedHeadFetch
        options.vodStartsPromptly = resolved.vodStartsPromptly
        options.sourceTailPrefetchBytes = resolved.sourceTailPrefetchBytes
        options.vodSegmentDuration = resolved.vodSegmentDuration
    }

    private static func flag(_ key: String, custom: [String: String]) -> Bool {
        custom[key] == "1"
    }

    private static func integer(_ key: String, custom: [String: String]) -> Int? {
        guard let rawValue = custom[key] else { return nil }
        return Int(rawValue)
    }

    private static func double(_ key: String, custom: [String: String]) -> Double? {
        guard let rawValue = custom[key] else { return nil }
        return Double(rawValue)
    }
}
