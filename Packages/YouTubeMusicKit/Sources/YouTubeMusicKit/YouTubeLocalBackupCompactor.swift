import Foundation

enum YouTubeLocalBackupCompactor {
    static func encoded(
        _ backup: YouTubeLocalBackup,
        maximumBytes: Int = YouTubeLocalBackup.maximumBytes
    ) throws -> (backup: YouTubeLocalBackup, data: Data) {
        let normalized = try backup.validated()
        let fullData = try encode(normalized)
        guard fullData.count > maximumBytes else {
            return (normalized, fullData)
        }

        var candidate = normalized
        for collection in [
            Collection.watchLater,
            .favorites,
            .playlists,
            .subscriptions,
            .savedCollections,
        ] {
            let result = try bestPrefix(
                of: collection,
                in: candidate,
                maximumBytes: maximumBytes
            )
            candidate = result.backup
            if result.data.count <= maximumBytes {
                return result
            }
        }
        throw YouTubeLocalDataError.localBackupTooLarge(fullData.count)
    }

    static func decode(_ data: Data) throws -> YouTubeLocalBackup {
        guard data.count <= YouTubeLocalBackup.maximumBytes else {
            throw YouTubeLocalDataError.localBackupTooLarge(data.count)
        }
        do {
            return try JSONDecoder().decode(YouTubeLocalBackup.self, from: data).validated()
        } catch let error as YouTubeLocalDataError {
            throw error
        } catch {
            throw YouTubeLocalDataError.corruptLocalBackup
        }
    }

    static func encode(_ backup: YouTubeLocalBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(backup)
    }

    private static func bestPrefix(
        of collection: Collection,
        in backup: YouTubeLocalBackup,
        maximumBytes: Int
    ) throws -> (backup: YouTubeLocalBackup, data: Data) {
        let count = count(for: collection, in: backup)
        var low = 0
        var high = count
        var best: (backup: YouTubeLocalBackup, data: Data)?

        while low <= high {
            let middle = (low + high) / 2
            let candidate = applyingPrefix(middle, of: collection, to: backup)
            let data = try encode(candidate)
            if data.count <= maximumBytes {
                best = (candidate, data)
                low = middle + 1
            } else {
                high = middle - 1
            }
        }

        if let best {
            return best
        }
        let empty = applyingPrefix(0, of: collection, to: backup)
        return (empty, try encode(empty))
    }

    private static func count(
        for collection: Collection,
        in backup: YouTubeLocalBackup
    ) -> Int {
        switch collection {
        case .subscriptions: return backup.subscriptions.count
        case .playlists: return backup.playlists.count
        case .favorites: return backup.favorites.count
        case .watchLater: return backup.watchLater.count
        case .savedCollections: return backup.savedCollections.count
        }
    }

    private static func applyingPrefix(
        _ count: Int,
        of collection: Collection,
        to backup: YouTubeLocalBackup
    ) -> YouTubeLocalBackup {
        var copy = backup
        switch collection {
        case .subscriptions:
            copy.subscriptions = Array(copy.subscriptions.prefix(count))
        case .playlists:
            copy.playlists = Array(copy.playlists.prefix(count))
        case .favorites:
            copy.favorites = Array(copy.favorites.prefix(count))
        case .watchLater:
            copy.watchLater = Array(copy.watchLater.prefix(count))
        case .savedCollections:
            copy.savedCollections = Array(copy.savedCollections.prefix(count))
        }
        return copy
    }

    private enum Collection {
        case subscriptions
        case playlists
        case favorites
        case watchLater
        case savedCollections
    }
}
