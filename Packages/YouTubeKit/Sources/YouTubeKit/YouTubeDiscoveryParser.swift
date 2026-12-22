import Foundation

public enum YouTubeDiscoveryParser: Sendable {
    private static let rendererKeys = [
        "videoRenderer",
        "gridVideoRenderer",
        "compactVideoRenderer",
        "playlistVideoRenderer",
        "playlistPanelVideoRenderer",
        "reelItemRenderer",
        "shortsLockupViewModel",
        "tileRenderer",
        "lockupViewModel",
        "channelRenderer",
        "playlistRenderer",
    ]

    public static func items(
        from answer: [String: Any],
        limit: Int = 30
    ) -> [YouTubeDiscoveryItem] {
        guard limit > 0 else { return [] }
        var found: [YouTubeDiscoveryItem] = []
        walk(answer, into: &found)
        return deduplicated(found, limit: limit)
    }

    public static func playlistItems(
        from answer: [String: Any],
        limit: Int = 100
    ) -> [YouTubeDiscoveryItem] {
        guard limit > 0 else { return [] }
        var found: [YouTubeDiscoveryItem] = []
        collectPlaylistVideos(answer, into: &found)
        if found.isEmpty {
            return items(from: answer, limit: limit)
        }
        return deduplicated(found, limit: limit)
    }

    private static func deduplicated(
        _ found: [YouTubeDiscoveryItem],
        limit: Int
    ) -> [YouTubeDiscoveryItem] {
        var seen: Set<String> = []
        return Array(found.filter { seen.insert($0.id).inserted }.prefix(limit))
    }

    private static func collectPlaylistVideos(
        _ node: Any,
        into found: inout [YouTubeDiscoveryItem],
        depth: Int = 0
    ) {
        guard depth < 32 else { return }
        if let array = node as? [Any] {
            for value in array {
                if !found.isEmpty { return }
                collectPlaylistVideos(value, into: &found, depth: depth + 1)
            }
            return
        }
        guard let dictionary = node as? [String: Any] else { return }
        if let list = dictionary["playlistVideoListRenderer"] as? [String: Any] {
            for content in list["contents"] as? [[String: Any]] ?? [] {
                walk(content, into: &found, depth: depth + 1)
            }
            return
        }
        for value in YouTubeJSON.orderedChildren(dictionary) {
            if !found.isEmpty { return }
            collectPlaylistVideos(value, into: &found, depth: depth + 1)
        }
    }

    private static func walk(
        _ node: Any,
        into found: inout [YouTubeDiscoveryItem],
        depth: Int = 0
    ) {
        guard depth < 32 else { return }
        if let array = node as? [Any] {
            for value in array {
                walk(value, into: &found, depth: depth + 1)
            }
            return
        }
        guard let dictionary = node as? [String: Any] else { return }
        for key in rendererKeys {
            guard let value = dictionary[key] else { continue }
            parseRenderer(key: key, value: value, from: dictionary, into: &found)
            return
        }
        for value in YouTubeJSON.orderedChildren(dictionary) {
            walk(value, into: &found, depth: depth + 1)
        }
    }

    private static func parseRenderer(
        key: String,
        value: Any,
        from dictionary: [String: Any],
        into found: inout [YouTubeDiscoveryItem]
    ) {
        if key == "lockupViewModel" {
            guard let lockup = value as? [String: Any] else { return }
            parseLockup(lockup, from: dictionary, into: &found)
            return
        }
        if key == "channelRenderer" || key == "playlistRenderer" {
            guard let renderer = value as? [String: Any] else { return }
            if let collection = collection(from: renderer, kind: key) {
                found.append(key == "channelRenderer" ? .channel(collection) : .playlist(collection))
            }
            return
        }
        if let video = YouTubeUpNextParser.items(from: dictionary).first {
            found.append(.video(video))
        }
    }

    private static func parseLockup(
        _ lockup: [String: Any],
        from dictionary: [String: Any],
        into found: inout [YouTubeDiscoveryItem]
    ) {
        let contentType = (lockup["contentType"] as? String ?? "").uppercased()
        if contentType.contains("VIDEO") {
            if let video = YouTubeUpNextParser.items(from: dictionary).first {
                found.append(.video(video))
            }
            return
        }
        let isChannel = contentType.contains("CHANNEL")
        let isPlaylist = contentType.contains("PLAYLIST")
        guard isChannel || isPlaylist,
              let id = nonEmpty(lockup["contentId"] as? String) else {
            return
        }
        let metadata = (lockup["metadata"] as? [String: Any])?["lockupMetadataViewModel"] as? [String: Any]
        let title = nonEmpty((metadata?["title"] as? [String: Any])?["content"] as? String) ?? id
        let rows = ((metadata?["metadata"] as? [String: Any])?["contentMetadataViewModel"] as? [String: Any])?["metadataRows"] as? [[String: Any]]
        let subtitle = rows?.compactMap { row in
            let parts = row["metadataParts"] as? [[String: Any]] ?? []
            let value = parts.compactMap { part in
                (part["text"] as? [String: Any])?["content"] as? String
            }.joined(separator: " ")
            return value.isEmpty ? nil : value
        }.joined(separator: " · ")
        let image = (((lockup["contentImage"] as? [String: Any])?["thumbnailViewModel"] as? [String: Any])?["image"] as? [String: Any])
        let sources = image?["sources"] as? [[String: Any]] ?? image?["thumbnails"] as? [[String: Any]]
        var browseID = id
        if isPlaylist, !browseID.hasPrefix("VL") {
            browseID = "VL" + browseID
        }
        let collection = YouTubeDiscoveryCollection(
            id: id,
            browseID: browseID,
            title: title,
            subtitle: subtitle?.isEmpty == false ? subtitle : nil,
            thumbnailURL: sources?.last?["url"] as? String
        )
        found.append(isChannel ? .channel(collection) : .playlist(collection))
    }

    private static func collection(
        from renderer: [String: Any],
        kind: String
    ) -> YouTubeDiscoveryCollection? {
        let isChannel = kind == "channelRenderer"
        let rawID = (isChannel ? renderer["channelId"] : renderer["playlistId"]) as? String
        let endpointID = ((renderer["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String
        guard let id = nonEmpty(rawID) ?? nonEmpty(endpointID) else {
            return nil
        }
        var browseID = nonEmpty(endpointID) ?? id
        if !isChannel, !browseID.hasPrefix("VL") {
            browseID = "VL" + browseID
        }
        let title = text(of: renderer["title"]) ?? id
        let subtitle: String?
        if isChannel {
            subtitle = joinedNonEmpty([
                text(of: renderer["subscriberCountText"]),
                text(of: renderer["videoCountText"]),
            ])
        } else {
            subtitle = text(of: renderer["shortBylineText"])
                ?? text(of: renderer["longBylineText"])
                ?? text(of: renderer["videoCountText"])
        }
        let thumbnails = (renderer["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return YouTubeDiscoveryCollection(
            id: id,
            browseID: browseID,
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnails?.last?["url"] as? String
        )
    }

    private static func joinedNonEmpty(_ values: [String?]) -> String? {
        let joined = values.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return joined.isEmpty ? nil : joined
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private static func text(of object: Any?) -> String? {
        nonEmpty(YouTubeJSON.text(of: object))
    }
}
