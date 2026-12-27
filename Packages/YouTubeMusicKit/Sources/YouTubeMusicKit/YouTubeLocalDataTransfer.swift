import Foundation

public enum YouTubeLocalDataTransfer {
    public static let maximumBytes = 1_024 * 1_024

    private static let topLevelKeys: Set<String> = [
        "schemaVersion",
        "settings",
        "recents",
        "progress",
        "favorites",
        "musicQueue",
        "musicPlaylists",
        "savedCollections",
        "subscriptions",
        "history",
        "watchLater",
        "searchHistory",
        "playbackPreferences",
        "contentFilters",
    ]

    public static func encode(_ snapshot: YouTubeLocalSnapshot) throws -> Data {
        let normalized = try snapshot.validated()
        guard normalized.schemaVersion == YouTubeLocalSnapshot.currentSchemaVersion else {
            throw YouTubeLocalDataError.corruptTransfer
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(normalized)
        guard data.count <= maximumBytes else {
            throw YouTubeLocalDataError.transferTooLarge(data.count)
        }
        let verified = try decode(data)
        guard verified == normalized else {
            throw YouTubeLocalDataError.corruptTransfer
        }
        return data
    }

    public static func decode(_ data: Data) throws -> YouTubeLocalSnapshot {
        guard !data.isEmpty else {
            throw YouTubeLocalDataError.corruptTransfer
        }
        guard data.count <= maximumBytes else {
            throw YouTubeLocalDataError.transferTooLarge(data.count)
        }
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any],
                  Set(dictionary.keys) == topLevelKeys else {
                throw YouTubeLocalDataError.corruptTransfer
            }
            let decoded = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)
            guard decoded.schemaVersion == YouTubeLocalSnapshot.currentSchemaVersion else {
                throw YouTubeLocalDataError.unsupportedSchemaVersion(decoded.schemaVersion)
            }
            let normalized = try decoded.validated()
            guard normalized == decoded else {
                throw YouTubeLocalDataError.corruptTransfer
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let canonicalData = try encoder.encode(normalized)
            let canonicalObject = try JSONSerialization.jsonObject(with: canonicalData)
            guard let actual = object as? NSDictionary,
                  let expected = canonicalObject as? NSDictionary,
                  actual.isEqual(expected) else {
                throw YouTubeLocalDataError.corruptTransfer
            }
            return normalized
        } catch let error as YouTubeLocalDataError {
            throw error
        } catch {
            throw YouTubeLocalDataError.corruptTransfer
        }
    }
}
