import Foundation

public enum YouTubeTrackSelectionPolicy: Sendable {
    public static func match(
        _ preference: YouTubePlaybackTrackPreference,
        in candidates: [YouTubePlaybackTrackCandidate]
    ) -> YouTubePlaybackTrackCandidate? {
        guard preference.isValid else { return nil }
        let valid = candidates.filter { $0.preference.isValid }
        let identical = valid.filter { $0.preference.id == preference.id }
        if identical.count == 1 {
            return identical[0]
        }
        let pool = identical.isEmpty ? valid : identical
        let stable = pool.filter { candidate in
            Self.equal(candidate.preference.languageCode, preference.languageCode)
                && Self.equal(candidate.preference.kind, preference.kind)
                && Self.equal(candidate.preference.translationLanguageCode, preference.translationLanguageCode)
                && Self.equal(candidate.preference.codec, preference.codec)
                && candidate.preference.channels == preference.channels
                && candidate.preference.isCommentary == preference.isCommentary
                && candidate.preference.isVisualImpaired == preference.isVisualImpaired
        }
        let named = stable.filter { $0.preference.name == preference.name }
        if named.count == 1 {
            return named[0]
        }
        return stable.count == 1 ? stable[0] : nil
    }

    private static func equal(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (lhs?, rhs?):
            return lhs.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                == rhs.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        default: return false
        }
    }
}
