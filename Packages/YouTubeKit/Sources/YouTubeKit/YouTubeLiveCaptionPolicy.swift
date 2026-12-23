import Foundation

public enum YouTubeLiveCaptionPolicy: Sendable {
    public static func automaticTrackIndex(
        in tracks: [YouTubeCaptionTrack],
        preferredLanguage: String?,
        isEnabled: Bool
    ) -> Int? {
        guard isEnabled, !tracks.isEmpty else { return nil }
        if let preferred = baseLanguage(preferredLanguage),
           let match = tracks.firstIndex(where: { baseLanguage($0.translationLanguageCode ?? $0.languageCode) == preferred }) {
            return match
        }
        return tracks.firstIndex { $0.translationLanguageCode == nil } ?? 0
    }

    private static func baseLanguage(_ identifier: String?) -> String? {
        guard let component = identifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .split(separator: "-")
            .first
        else { return nil }
        let language = component.lowercased()
        guard (2...3).contains(language.count), language != "und" else { return nil }
        return language
    }
}
