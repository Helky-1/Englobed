import Foundation

public enum YouTubeUpNextParser: Sendable {
    public static func items(from answer: [String: Any]) -> [YouTubeUpNextItem] {
        var found: [YouTubeUpNextItem] = []
        if let contents = YouTubeJSON.dig(
            answer,
            "contents",
            "twoColumnWatchNextResults",
            "secondaryResults",
            "secondaryResultsRenderer",
            "contents"
        ) as? [[String: Any]] {
            for content in contents {
                collectRenderer(in: content, into: &found)
            }
        }
        if let queueDatas = answer["queueDatas"] as? [[String: Any]] {
            for data in queueDatas {
                guard let panel = (data["content"] as? [String: Any])?["playlistPanelRenderer"] as? [String: Any] else {
                    continue
                }
                for content in panel["contents"] as? [[String: Any]] ?? [] {
                    collectRenderer(in: content, into: &found)
                }
            }
        }
        if found.isEmpty {
            walk(answer) { node in
                _ = appendDirectRenderer(in: node, into: &found)
            }
        }
        var seen = Set<String>()
        return found.filter { seen.insert($0.videoID.rawValue).inserted }
    }

    public static func items(
        from answer: [String: Any],
        excluding videoID: YouTubeVideoID,
        limit: Int
    ) -> [YouTubeUpNextItem] {
        let items = items(from: answer).filter { $0.videoID != videoID }
        return Array(items.prefix(max(0, limit)))
    }

    private static func collectRenderer(
        in content: [String: Any],
        into found: inout [YouTubeUpNextItem]
    ) {
        if appendDirectRenderer(in: content, into: &found) {
            return
        }
        if let rich = content["richItemRenderer"] as? [String: Any],
           let richContent = rich["content"] as? [String: Any],
           appendDirectRenderer(in: richContent, into: &found) {
            return
        }
        walk(content) { node in
            _ = appendDirectRenderer(in: node, into: &found)
        }
    }

    private static func appendDirectRenderer(
        in content: [String: Any],
        into found: inout [YouTubeUpNextItem]
    ) -> Bool {
        if let lockup = content["lockupViewModel"] as? [String: Any] {
            if let item = parseLockup(lockup) { found.append(item) }
            return true
        }
        if let short = content["shortsLockupViewModel"] as? [String: Any] {
            if let item = parseShort(short) { found.append(item) }
            return true
        }
        if let reel = content["reelItemRenderer"] as? [String: Any] {
            if let item = parseReel(reel) { found.append(item) }
            return true
        }
        if let tile = content["tileRenderer"] as? [String: Any] {
            if let item = parseTile(tile) { found.append(item) }
            return true
        }
        if let compact = content["compactVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(compact) { found.append(item) }
            return true
        }
        if let video = content["videoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return true
        }
        if let video = content["gridVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return true
        }
        if let video = content["playlistVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return true
        }
        if let panel = content["playlistPanelVideoRenderer"] as? [String: Any] {
            if let item = parsePanelVideo(panel) { found.append(item) }
            return true
        }
        return false
    }

    private static func parseLockup(_ lockup: [String: Any]) -> YouTubeUpNextItem? {
        let contentType = lockup["contentType"] as? String ?? ""
        guard contentType.contains("VIDEO"),
              let rawID = lockup["contentId"] as? String,
              let videoID = YouTubeVideoID(rawID) else {
            return nil
        }
        let metadata = (lockup["metadata"] as? [String: Any])?["lockupMetadataViewModel"] as? [String: Any]
        let title = YouTubeJSON.text(of: metadata?["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let rows = ((metadata?["metadata"] as? [String: Any])?["contentMetadataViewModel"] as? [String: Any])?["metadataRows"] as? [[String: Any]] ?? []
        let channel = rows.first.flatMap { rowTexts($0).first }
        let secondary: [String] = rows.dropFirst().first.map { rowTexts($0) } ?? []
        let command = lockupCommand(lockup)
        let watch = command?["watchEndpoint"] as? [String: Any]
        let reel = command?["reelWatchEndpoint"] as? [String: Any]
        var duration: Int?
        var isLive = false
        walk(lockup) { node in
            guard let badge = node["thumbnailBadgeViewModel"] as? [String: Any] else { return }
            let text = YouTubeJSON.text(of: badge["text"])
            if duration == nil, let text {
                duration = parseDuration(text)
            }
            let style = (badge["badgeStyle"] as? String ?? "").uppercased()
            if style.contains("LIVE") || text?.uppercased() == "LIVE" {
                isLive = true
            }
        }
        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: channel,
            channelID: watch?["channelId"] as? String ?? reel?["channelId"] as? String,
            durationSeconds: duration,
            thumbnailURL: lockupThumbnail(lockup),
            viewCountText: secondary.first,
            publishedTimeText: secondary.count > 1 ? secondary.dropFirst().joined(separator: " · ") : nil,
            isLive: isLive,
            isShort: reel != nil || contentType.contains("SHORT")
        )
    }

    private static func parseCompact(_ compact: [String: Any]) -> YouTubeUpNextItem? {
        guard let rawID = compact["videoId"] as? String,
              let videoID = YouTubeVideoID(rawID) else {
            return nil
        }
        let title = YouTubeJSON.text(of: compact["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let channel = YouTubeJSON.text(of: compact["longBylineText"])
            ?? YouTubeJSON.text(of: compact["shortBylineText"])
            ?? YouTubeJSON.text(of: compact["ownerText"])
        let duration = (compact["lengthSeconds"] as? String).flatMap { Int($0) }
            ?? YouTubeJSON.text(of: compact["lengthText"]).flatMap { parseDuration($0) }
        let thumbnails = (compact["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: channel,
            channelID: channelID(from: compact),
            durationSeconds: duration,
            thumbnailURL: thumbnails?.last?["url"] as? String,
            viewCountText: YouTubeJSON.text(of: compact["viewCountText"])
                ?? YouTubeJSON.text(of: compact["shortViewCountText"]),
            publishedTimeText: YouTubeJSON.text(of: compact["publishedTimeText"]),
            isLive: containsLiveBadge(in: compact),
            isShort: false
        )
    }

    private static func parsePanelVideo(_ video: [String: Any]) -> YouTubeUpNextItem? {
        var normalized = video
        if normalized["videoId"] == nil {
            normalized["videoId"] = YouTubeJSON.dig(
                video,
                "navigationEndpoint",
                "watchEndpoint",
                "videoId"
            )
        }
        return parseCompact(normalized)
    }

    private static func parseReel(_ reel: [String: Any]) -> YouTubeUpNextItem? {
        var normalized = reel
        if normalized["videoId"] == nil {
            normalized["videoId"] = YouTubeJSON.dig(
                reel,
                "navigationEndpoint",
                "reelWatchEndpoint",
                "videoId"
            ) ?? YouTubeJSON.dig(reel, "navigationEndpoint", "watchEndpoint", "videoId")
        }
        guard let item = parseCompact(normalized) else { return nil }
        return YouTubeUpNextItem(
            videoID: item.videoID,
            title: item.title,
            channelName: item.channelName,
            channelID: item.channelID,
            durationSeconds: item.durationSeconds,
            thumbnailURL: item.thumbnailURL,
            viewCountText: item.viewCountText,
            publishedTimeText: item.publishedTimeText,
            isLive: item.isLive,
            isShort: true
        )
    }

    private static func parseShort(_ short: [String: Any]) -> YouTubeUpNextItem? {
        let command = short["onTap"] as? [String: Any]
        let reel = (command?["innertubeCommand"] as? [String: Any])?["reelWatchEndpoint"] as? [String: Any]
        guard let rawID = reel?["videoId"] as? String,
              let videoID = YouTubeVideoID(rawID) else {
            return nil
        }
        let overlay = short["overlayMetadata"] as? [String: Any]
        let title = YouTubeJSON.text(of: overlay?["primaryText"]) ?? ""
        guard !title.isEmpty else { return nil }
        let reelThumbnails = (reel?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        let image = (short["thumbnailViewModel"] as? [String: Any])?["image"] as? [String: Any]
        let sources = image?["sources"] as? [[String: Any]] ?? image?["thumbnails"] as? [[String: Any]]
        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: nil,
            channelID: reel?["channelId"] as? String,
            durationSeconds: nil,
            thumbnailURL: reelThumbnails?.last?["url"] as? String ?? sources?.last?["url"] as? String,
            viewCountText: YouTubeJSON.text(of: overlay?["secondaryText"]),
            publishedTimeText: nil,
            isLive: false,
            isShort: true
        )
    }

    private static func parseTile(_ tile: [String: Any]) -> YouTubeUpNextItem? {
        var normalized = tile
        if normalized["videoId"] == nil {
            normalized["videoId"] = YouTubeJSON.dig(
                tile,
                "navigationEndpoint",
                "watchEndpoint",
                "videoId"
            )
        }
        if normalized["title"] == nil {
            normalized["title"] = YouTubeJSON.dig(tile, "metadata", "title")
        }
        if normalized["longBylineText"] == nil {
            normalized["longBylineText"] = tile["channelName"]
        }
        return parseCompact(normalized)
    }

    private static func lockupCommand(_ lockup: [String: Any]) -> [String: Any]? {
        if let command = YouTubeJSON.dig(
            lockup,
            "rendererContext",
            "commandContext",
            "onTap",
            "innertubeCommand"
        ) as? [String: Any] {
            return command
        }
        return YouTubeJSON.dig(lockup, "onTap", "innertubeCommand") as? [String: Any]
    }

    private static func lockupThumbnail(_ lockup: [String: Any]) -> String? {
        let image = YouTubeJSON.dig(lockup, "contentImage", "thumbnailViewModel", "image") as? [String: Any]
            ?? YouTubeJSON.dig(lockup, "thumbnailViewModel", "image") as? [String: Any]
        let sources = image?["sources"] as? [[String: Any]] ?? image?["thumbnails"] as? [[String: Any]]
        return sources?.last?["url"] as? String
    }

    private static func rowTexts(_ row: [String: Any]) -> [String] {
        let parts = row["metadataParts"] as? [[String: Any]] ?? []
        return parts.compactMap { YouTubeJSON.text(of: $0["text"]) }
    }

    private static func channelID(from renderer: [String: Any]) -> String? {
        if let value = YouTubeJSON.dig(renderer, "navigationEndpoint", "watchEndpoint", "channelId") as? String {
            return value
        }
        for key in ["ownerText", "longBylineText", "shortBylineText"] {
            guard let runs = renderer[key] as? [String: Any],
                  let values = runs["runs"] as? [[String: Any]] else {
                continue
            }
            for run in values {
                if let value = YouTubeJSON.dig(run, "navigationEndpoint", "browseEndpoint", "browseId") as? String {
                    return value
                }
            }
        }
        return nil
    }

    private static func containsLiveBadge(in renderer: [String: Any]) -> Bool {
        var found = false
        walk(renderer) { node in
            let style = (node["badgeStyle"] as? String ?? "").uppercased()
            let text = YouTubeJSON.text(of: node["text"])?.uppercased()
            if style.contains("LIVE") || text == "LIVE" {
                found = true
            }
        }
        return found
    }

    private static func walk(_ node: Any, _ visit: ([String: Any]) -> Void, depth: Int = 0) {
        guard depth < 32 else { return }
        if let dictionary = node as? [String: Any] {
            visit(dictionary)
            for value in YouTubeJSON.orderedChildren(dictionary) {
                walk(value, visit, depth: depth + 1)
            }
        } else if let array = node as? [Any] {
            for value in array {
                walk(value, visit, depth: depth + 1)
            }
        }
    }

    private static func parseDuration(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2 || parts.count == 3,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else {
            return nil
        }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        if parts.count == 2 { return numbers[0] * 60 + numbers[1] }
        return numbers[0] * 3600 + numbers[1] * 60 + numbers[2]
    }
}
