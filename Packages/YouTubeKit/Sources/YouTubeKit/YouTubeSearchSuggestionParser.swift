import Foundation

public enum YouTubeSearchSuggestionParser: Sendable {
    public static let maximumPayloadBytes = 64 * 1_024

    public static func suggestions(from data: Data, limit: Int = 8) throws -> [String] {
        guard limit > 0 else { return [] }
        guard data.count <= maximumPayloadBytes,
              var text = String(data: data, encoding: .utf8) else {
            throw YouTubeError.invalidResponse
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.firstIndex(of: "("), let end = text.lastIndex(of: ")"), start < end {
            text = String(text[text.index(after: start)..<end])
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: Data(text.utf8))
        } catch {
            throw YouTubeError.invalidResponse
        }
        guard let envelope = object as? [Any], envelope.count >= 2 else {
            throw YouTubeError.invalidResponse
        }
        let values: [String]
        if let strings = envelope[1] as? [String] {
            values = strings
        } else if let entries = envelope[1] as? [Any] {
            values = entries.compactMap { entry in
                guard let pair = entry as? [Any] else { return nil }
                return pair.first as? String
            }
        } else {
            throw YouTubeError.invalidResponse
        }
        var seen: Set<String> = []
        let unique = values.compactMap { YouTubeSearchQuery.normalized($0) }.filter { suggestion in
            guard let key = YouTubeSearchQuery.deduplicationKey(suggestion) else { return false }
            return seen.insert(key).inserted
        }
        return Array(unique.prefix(limit))
    }
}
