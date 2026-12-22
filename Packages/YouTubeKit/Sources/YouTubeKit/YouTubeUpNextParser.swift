import Foundation

/// Parsing défensif des recommandations de l'endpoint `next` de www.youtube.com.
///
/// YouTube a migré ses renderers : les recommandations sont aujourd'hui des
/// `lockupViewModel` (`contentType` VIDEO), autrefois des `compactVideoRenderer` ;
/// dans un contexte de playlist ce sont des `playlistPanelVideoRenderer`.
///
/// L'ordre compte (la première recommandation est celle proposée) : les
/// dictionnaires Swift n'itèrent pas dans l'ordre du document, donc l'extraction
/// suit des **chemins explicites** — les tableaux JSON, eux, préservent l'ordre —
/// avec un repli en parcours profond pour les formes inattendues.
public enum YouTubeUpNextParser: Sendable {

    /// Les recommandations d'une réponse `next`, dédoublonnées par video ID.
    public static func items(from answer: [String: Any]) -> [YouTubeUpNextItem] {
        var found: [YouTubeUpNextItem] = []

        // 1. Recommandations « watch next » (chemin principal).
        if let contents = dig(answer, "contents", "twoColumnWatchNextResults", "secondaryResults", "secondaryResultsRenderer", "contents") as? [[String: Any]] {
            for content in contents {
                collectRenderer(in: content, into: &found)
            }
        }
        // 2. File de playlist (queueDatas).
        if let queueDatas = answer["queueDatas"] as? [[String: Any]] {
            for data in queueDatas {
                guard let panel = (data["content"] as? [String: Any])?["playlistPanelRenderer"] as? [String: Any] else { continue }
                for content in panel["contents"] as? [[String: Any]] ?? [] {
                    collectRenderer(in: content, into: &found)
                }
            }
        }
        // 3. Repli : formes inattendues (ordre au mieux).
        if found.isEmpty {
            walk(answer) { node in
                collectRenderer(in: node, into: &found)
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

    /// Extrait le renderer vidéo d'un élément de contenu (clé directe, sinon
    /// parcours de l'élément — qui ne porte en pratique qu'un renderer).
    private static func collectRenderer(in content: [String: Any], into found: inout [YouTubeUpNextItem]) {
        if let lockup = content["lockupViewModel"] as? [String: Any] {
            if let item = parseLockup(lockup) { found.append(item) }
            return
        }
        if let compact = content["compactVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(compact) { found.append(item) }
            return
        }
        if let video = content["videoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return
        }
        if let video = content["gridVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return
        }
        if let video = content["playlistVideoRenderer"] as? [String: Any] {
            if let item = parseCompact(video) { found.append(item) }
            return
        }
        if let panel = content["playlistPanelVideoRenderer"] as? [String: Any] {
            if let item = parsePanelVideo(panel) { found.append(item) }
            return
        }
        walk(content) { node in
            if let lockup = node["lockupViewModel"] as? [String: Any] {
                if let item = parseLockup(lockup) { found.append(item) }
            } else if let compact = node["compactVideoRenderer"] as? [String: Any] {
                if let item = parseCompact(compact) { found.append(item) }
            } else if let video = node["videoRenderer"] as? [String: Any] {
                if let item = parseCompact(video) { found.append(item) }
            } else if let video = node["gridVideoRenderer"] as? [String: Any] {
                if let item = parseCompact(video) { found.append(item) }
            } else if let video = node["playlistVideoRenderer"] as? [String: Any] {
                if let item = parseCompact(video) { found.append(item) }
            } else if let panel = node["playlistPanelVideoRenderer"] as? [String: Any] {
                if let item = parsePanelVideo(panel) { found.append(item) }
            }
        }
    }

    /// Navigation par chemin de clés.
    private static func dig(_ node: [String: Any], _ keys: String...) -> Any? {
        var current: Any? = node
        for key in keys {
            guard let dict = current as? [String: Any] else { return nil }
            current = dict[key]
        }
        return current
    }

    // MARK: - lockupViewModel (renderer courant, 2025+)

    private static func parseLockup(_ lockup: [String: Any]) -> YouTubeUpNextItem? {
        // Les lockups playlist / chaîne / short ne sont pas des vidéos à enchaîner.
        let contentType = lockup["contentType"] as? String ?? ""
        guard contentType.contains("VIDEO") else { return nil }
        guard let rawID = lockup["contentId"] as? String,
              let videoID = YouTubeVideoID(rawID) else { return nil }

        let metadata = (lockup["metadata"] as? [String: Any])?["lockupMetadataViewModel"] as? [String: Any]
        let title = (metadata?["title"] as? [String: Any])?["content"] as? String ?? ""
        guard !title.isEmpty else { return nil }

        // Chaîne : première ligne des métadonnées.
        var channel: String?
        let rows = ((metadata?["metadata"] as? [String: Any])?["contentMetadataViewModel"] as? [String: Any])?["metadataRows"] as? [[String: Any]]
        if let parts = rows?.first?["metadataParts"] as? [[String: Any]],
           let text = (parts.first?["text"] as? [String: Any])?["content"] as? String {
            channel = text
        }

        // Vignette : dernière source (meilleure résolution).
        let sources = (((lockup["contentImage"] as? [String: Any])?["thumbnailViewModel"] as? [String: Any])?["image"] as? [String: Any])?["sources"] as? [[String: Any]]
        let thumbnail = sources?.last?["url"] as? String

        // Durée : badge en bas de vignette (« 11:57 ») ; les badges « Live »,
        // « New »… ne parsent pas et sont ignorés.
        var duration: Int?
        walk(lockup) { node in
            guard duration == nil,
                  let badge = node["thumbnailBadgeViewModel"] as? [String: Any],
                  let text = badge["text"] as? String else { return }
            duration = parseDuration(text)
        }

        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: channel,
            durationSeconds: duration,
            thumbnailURL: thumbnail
        )
    }

    // MARK: - compactVideoRenderer (legacy)

    private static func parseCompact(_ compact: [String: Any]) -> YouTubeUpNextItem? {
        guard let rawID = compact["videoId"] as? String,
              let videoID = YouTubeVideoID(rawID) else { return nil }
        let title = text(of: compact["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let channel = text(of: compact["longBylineText"]) ?? text(of: compact["shortBylineText"])
        let duration = (compact["lengthSeconds"] as? String).flatMap { Int($0) }
            ?? text(of: compact["lengthText"]).flatMap { parseDuration($0) }
        let thumbnails = (compact["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: channel,
            durationSeconds: duration,
            thumbnailURL: thumbnails?.last?["url"] as? String
        )
    }

    // MARK: - playlistPanelVideoRenderer (contexte playlist)

    private static func parsePanelVideo(_ video: [String: Any]) -> YouTubeUpNextItem? {
        var rawID = video["videoId"] as? String
        if rawID == nil {
            rawID = ((video["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String
        }
        guard let rawID, let videoID = YouTubeVideoID(rawID) else { return nil }
        let title = text(of: video["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let channel = text(of: video["longBylineText"]) ?? text(of: video["shortBylineText"])
        let duration = (video["lengthSeconds"] as? String).flatMap { Int($0) }
        let thumbnails = (video["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return YouTubeUpNextItem(
            videoID: videoID,
            title: title,
            channelName: channel,
            durationSeconds: duration,
            thumbnailURL: thumbnails?.last?["url"] as? String
        )
    }

    // MARK: - Helpers

    /// Parcours en profondeur d'abord, dans l'ordre du document.
    private static func walk(_ node: Any, _ visit: ([String: Any]) -> Void) {
        if let dict = node as? [String: Any] {
            visit(dict)
            for value in dict.values {
                walk(value, visit)
            }
        } else if let array = node as? [Any] {
            for value in array {
                walk(value, visit)
            }
        }
    }

    /// Texte concaténé des `runs`, ou `simpleText`.
    private static func text(of object: Any?) -> String? {
        guard let dict = object as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        guard let runs = dict["runs"] as? [[String: Any]] else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined()
        return joined.isEmpty ? nil : joined
    }

    /// « 3:45 » → 225 ; « 1:02:03 » → 3723. Nil si ce n'est pas une durée.
    private static func parseDuration(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2 || parts.count == 3,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        if parts.count == 2 { return numbers[0] * 60 + numbers[1] }
        return numbers[0] * 3600 + numbers[1] * 60 + numbers[2]
    }
}
