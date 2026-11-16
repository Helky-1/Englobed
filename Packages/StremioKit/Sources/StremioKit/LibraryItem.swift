import Foundation

public struct LibraryState: Codable, Hashable, Sendable {
    public var lastWatched: FlexibleDate?
    public var timeWatched: UInt64
    public var timeOffset: UInt64
    public var overallTimeWatched: UInt64
    public var timesWatched: UInt32
    public var flaggedWatched: UInt32
    public var duration: UInt64
    public var video_id: String?
    public var watched: String?
    public var noNotif: Bool

    public init(
        lastWatched: FlexibleDate? = nil,
        timeWatched: UInt64 = 0,
        timeOffset: UInt64 = 0,
        overallTimeWatched: UInt64 = 0,
        timesWatched: UInt32 = 0,
        flaggedWatched: UInt32 = 0,
        duration: UInt64 = 0,
        video_id: String? = nil,
        watched: String? = nil,
        noNotif: Bool = false
    ) {
        self.lastWatched = lastWatched
        self.timeWatched = timeWatched
        self.timeOffset = timeOffset
        self.overallTimeWatched = overallTimeWatched
        self.timesWatched = timesWatched
        self.flaggedWatched = flaggedWatched
        self.duration = duration
        self.video_id = video_id
        self.watched = watched
        self.noNotif = noNotif
    }

    /// Position in seconds for the player UI.
    public var positionSeconds: Double { Double(timeOffset) / 1000 }
    public var durationSeconds: Double { duration > 0 ? Double(duration) / 1000 : 0 }

    public static let watchedThreshold = 0.90

    public var isWatched: Bool {
        if flaggedWatched > 0 { return true }
        guard duration > 0 else { return false }
        return Double(timeOffset) >= Double(duration) * Self.watchedThreshold
    }
}

public struct LibraryItem: Codable, Hashable, Sendable, Identifiable {
    public var _id: String
    public var name: String
    public var type: String
    public var poster: String?
    public var removed: Bool
    public var temp: Bool
    public var _ctime: FlexibleDate?
    public var _mtime: FlexibleDate
    public var state: LibraryState

    public var id: String { _id }

    public init(
        _id: String,
        name: String,
        type: String,
        poster: String? = nil,
        removed: Bool = false,
        temp: Bool = false,
        _ctime: FlexibleDate? = nil,
        _mtime: FlexibleDate,
        state: LibraryState
    ) {
        self._id = _id
        self.name = name
        self.type = type
        self.poster = poster
        self.removed = removed
        self.temp = temp
        self._ctime = _ctime
        self._mtime = _mtime
        self.state = state
    }

    /// Local cache key `"{type}:{stremioID}"` — split on the first `:` only.
    public static func localKey(type: String, stremioID: String) -> String {
        "\(type):\(stremioID)"
    }

    public static func parseLocalKey(_ key: String) -> (type: String, stremioID: String)? {
        guard let idx = key.firstIndex(of: ":") else { return nil }
        let type = String(key[..<idx])
        let stremioID = String(key[key.index(after: idx)...])
        guard !type.isEmpty, !stremioID.isEmpty else { return nil }
        return (type, stremioID)
    }
}

public struct DatastorePutResult: Codable, Hashable, Sendable {
    public var success: Bool
}

/// Merge remote library into local: newest `_mtime` wins; on tie keep local without re-pushing.
public enum LibraryMerge {
    public enum Outcome: Equatable {
        case keepLocal
        case takeRemote(LibraryItem)
        /// Local newer — caller should push.
        case pushLocal
    }

    public static func resolve(local: LibraryItem?, remote: LibraryItem) -> Outcome {
        guard let local else { return .takeRemote(remote) }
        let lm = local._mtime.date
        let rm = remote._mtime.date
        if rm > lm { return .takeRemote(remote) }
        if lm > rm { return .pushLocal }
        return .keepLocal
    }
}
