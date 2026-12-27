import Foundation

public struct YouTubeMusicSavedCollection: Codable, Equatable, Sendable, Identifiable {
    public static let maximumParamsLength = 2_048

    public let browseID: String
    public let title: String
    public let kind: MusicCollectionKind
    public let params: String?
    public let subtitle: String?
    public let thumbnailURL: String?
    public let addedAt: TimeInterval

    public var id: String { browseID }
    public var isSupported: Bool {
        kind == .album || kind == .playlist || kind == .artist
    }

    public var collection: MusicCollection {
        MusicCollection(
            browseID: browseID,
            title: title,
            subtitle: subtitle,
            kind: kind,
            thumbnailURL: thumbnailURL,
            params: params
        )
    }

    public init(
        browseID: String,
        title: String,
        kind: MusicCollectionKind,
        params: String? = nil,
        subtitle: String? = nil,
        thumbnailURL: String? = nil,
        addedAt: TimeInterval
    ) {
        self.browseID = browseID
        self.title = title
        self.kind = kind
        self.params = params
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
        self.addedAt = addedAt
    }

    public func validated() throws -> YouTubeMusicSavedCollection {
        let trimmedBrowseID = browseID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBrowseID.isEmpty,
              trimmedBrowseID == browseID,
              browseID.count <= YouTubeLocalVideoMetadata.maximumTextLength,
              !trimmedTitle.isEmpty,
              trimmedTitle == title,
              title.count <= YouTubeLocalVideoMetadata.maximumTextLength,
              isSupported,
              Self.isValidOptionalText(params, maximumLength: Self.maximumParamsLength),
              Self.isValidOptionalText(
                subtitle,
                maximumLength: YouTubeLocalVideoMetadata.maximumTextLength
              ),
              addedAt.isFinite,
              addedAt >= 0 else {
            throw YouTubeLocalDataError.corruptSnapshot
        }
        return YouTubeMusicSavedCollection(
            browseID: browseID,
            title: title,
            kind: kind,
            params: params,
            subtitle: subtitle,
            thumbnailURL: YouTubeLocalVideoMetadata.validatedThumbnailURL(thumbnailURL),
            addedAt: addedAt
        )
    }

    private static func isValidOptionalText(_ value: String?, maximumLength: Int) -> Bool {
        guard let value else { return true }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed == value && value.count <= maximumLength
    }
}

public enum YouTubeMusicSavedCollectionPolicy: Sendable {
    public static let limitPerKind = 50

    public static func validated(
        _ entries: [YouTubeMusicSavedCollection]
    ) -> [YouTubeMusicSavedCollection] {
        var seen: Set<String> = []
        var counts: [MusicCollectionKind: Int] = [:]
        return entries.compactMap { entry in
            guard let validated = try? entry.validated(),
                  seen.insert(validated.id).inserted else {
                return nil
            }
            let count = counts[validated.kind, default: 0]
            guard count < limitPerKind else { return nil }
            counts[validated.kind] = count + 1
            return validated
        }
    }

    public static func contains(
        _ browseID: String,
        in entries: [YouTubeMusicSavedCollection]
    ) -> Bool {
        entries.contains { $0.browseID == browseID }
    }

    public static func count(
        of kind: MusicCollectionKind,
        in entries: [YouTubeMusicSavedCollection]
    ) -> Int {
        entries.reduce(into: 0) { count, entry in
            if entry.kind == kind { count += 1 }
        }
    }

    public static func adding(
        _ entry: YouTubeMusicSavedCollection,
        to entries: [YouTubeMusicSavedCollection]
    ) -> [YouTubeMusicSavedCollection]? {
        if contains(entry.browseID, in: entries) { return entries }
        guard let validated = try? entry.validated(),
              count(of: validated.kind, in: entries) < limitPerKind else {
            return nil
        }
        return [validated] + entries
    }

    public static func removing(
        _ browseID: String,
        from entries: [YouTubeMusicSavedCollection]
    ) -> [YouTubeMusicSavedCollection] {
        entries.filter { $0.browseID != browseID }
    }

    public static func toggling(
        _ entry: YouTubeMusicSavedCollection,
        in entries: [YouTubeMusicSavedCollection]
    ) -> [YouTubeMusicSavedCollection]? {
        if contains(entry.browseID, in: entries) {
            return removing(entry.browseID, from: entries)
        }
        return adding(entry, to: entries)
    }
}
