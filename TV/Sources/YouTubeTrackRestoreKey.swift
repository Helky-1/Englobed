import YouTubeKit

enum YouTubeTrackRestoreKey {
    static func make(
        generation: UInt64,
        preference: YouTubePlaybackTrackPreference?,
        candidates: [YouTubePlaybackTrackCandidate],
        explicit: Bool? = nil,
        enabled: Bool? = nil
    ) -> String {
        let candidateKey = candidates.map {
            "\($0.engineID):\($0.preference.id):\($0.preference.name)"
        }.joined(separator: ",")
        return [
            String(generation),
            preference?.id ?? "automatic",
            String(explicit ?? false),
            String(enabled ?? false),
            candidateKey,
        ].joined(separator: "|")
    }
}
