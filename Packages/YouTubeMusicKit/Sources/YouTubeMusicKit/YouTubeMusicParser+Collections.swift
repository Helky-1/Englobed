import Foundation

extension YouTubeMusicParser {
    public static func collectionPage(from answer: [String: Any]) -> MusicCollectionPage {
        var title = ""
        var subtitle: String?
        var author: String?
        var authorBrowseID: String?
        var detailsText: String?
        var thumbnail: String?
        walk(answer) { node in
            guard title.isEmpty else { return }
            for key in ["musicDetailHeaderRenderer", "musicEditablePlaylistDetailHeaderRenderer",
                        "musicImmersiveHeaderRenderer", "musicResponsiveHeaderRenderer",
                        "musicVisualHeaderRenderer"] {
                guard let header = node[key] as? [String: Any] else { continue }
                title = firstText(in: header, key: "title") ?? ""
                subtitle = firstText(in: header, key: "subtitle") ?? firstText(in: header, key: "strapline")
                author = firstText(in: header, key: "straplineTextOne")
                authorBrowseID = browseID(in: header["straplineTextOne"])
                detailsText = firstText(in: header, key: "secondSubtitle")
                thumbnail = firstThumbnail(in: header)
                if !title.isEmpty { return }
            }
        }
        return MusicCollectionPage(
            title: title,
            subtitle: subtitle,
            author: author,
            authorBrowseID: authorBrowseID,
            detailsText: detailsText,
            thumbnailURL: thumbnail,
            shelves: shelves(from: answer)
        )
    }

    private static func browseID(in textObject: Any?) -> String? {
        guard let object = textObject as? [String: Any],
              let runs = object["runs"] as? [[String: Any]] else { return nil }
        for run in runs {
            guard let endpoint = run["navigationEndpoint"] as? [String: Any],
                  let browse = endpoint["browseEndpoint"] as? [String: Any],
                  let browseID = browse["browseId"] as? String, !browseID.isEmpty else { continue }
            return browseID
        }
        return nil
    }

    public static func collectionContinuation(from answer: [String: Any]) -> String? {
        for sectionList in collectionSectionLists(from: answer) {
            for content in sectionList["contents"] as? [[String: Any]] ?? [] {
                for key in ["musicPlaylistShelfRenderer", "musicShelfRenderer"] {
                    guard let renderer = content[key] as? [String: Any] else { continue }
                    return continuationToken(in: renderer)
                }
            }
        }
        for items in continuationItemGroups(from: answer) {
            guard items.contains(where: {
                $0["musicResponsiveListItemRenderer"] != nil || $0["continuationItemRenderer"] != nil
            }) else { continue }
            return continuationToken(in: items)
        }
        return nil
    }

    static func collectContinuationShelves(from answer: [String: Any], into found: inout [MusicShelf]) {
        for sectionList in continuationSectionLists(from: answer) {
            collectShelves(inSectionList: sectionList, into: &found)
        }
        for items in continuationItemGroups(from: answer) {
            if let shelf = parseShelf(["contents": items], carousel: false) {
                found.append(shelf)
            }
        }
    }

    private static func collectionSectionLists(from answer: [String: Any]) -> [[String: Any]] {
        var result: [[String: Any]] = []
        if let contents = answer["contents"] as? [String: Any],
           let twoColumn = contents["twoColumnBrowseResultsRenderer"] as? [String: Any],
           let sectionList = (twoColumn["secondaryContents"] as? [String: Any])?["sectionListRenderer"] as? [String: Any] {
            result.append(sectionList)
        }
        for tab in browseTabs(answer) {
            guard let content = (tab["tabRenderer"] as? [String: Any])?["content"] as? [String: Any],
                  let sectionList = content["sectionListRenderer"] as? [String: Any] else { continue }
            result.append(sectionList)
        }
        result.append(contentsOf: continuationSectionLists(from: answer))
        return result
    }

    private static func continuationSectionLists(from answer: [String: Any]) -> [[String: Any]] {
        guard let continuation = answer["continuationContents"] as? [String: Any] else { return [] }
        return ["sectionListContinuation", "sectionListContinuationRenderer"].compactMap { key in
            continuation[key] as? [String: Any]
        }
    }

    private static func continuationItemGroups(from answer: [String: Any]) -> [[[String: Any]]] {
        var groups: [[[String: Any]]] = []
        for responseKey in ["onResponseReceivedActions", "onResponseReceivedCommands"] {
            for action in answer[responseKey] as? [[String: Any]] ?? [] {
                for actionKey in ["appendContinuationItemsAction", "reloadContinuationItemsCommand"] {
                    guard let actionContent = action[actionKey] as? [String: Any],
                          let items = actionContent["continuationItems"] as? [[String: Any]] else { continue }
                    groups.append(items)
                }
            }
        }
        if let continuation = answer["continuationContents"] as? [String: Any] {
            if let items = continuation["continuationItems"] as? [[String: Any]] {
                groups.append(items)
            }
            for key in ["musicPlaylistShelfContinuationRenderer", "musicShelfContinuationRenderer"] {
                guard let renderer = continuation[key] as? [String: Any],
                      let items = renderer["contents"] as? [[String: Any]] else { continue }
                groups.append(items)
            }
        }
        return groups
    }

    private static func continuationToken(in node: Any, depth: Int = 0) -> String? {
        guard depth < 24 else { return nil }
        if let array = node as? [Any] {
            for value in array {
                if let token = continuationToken(in: value, depth: depth + 1) {
                    return token
                }
            }
            return nil
        }
        guard let dictionary = node as? [String: Any] else { return nil }
        if let token = (dictionary["nextContinuationData"] as? [String: Any])?["continuation"] as? String,
           !token.isEmpty {
            return token
        }
        if let token = (dictionary["continuationCommand"] as? [String: Any])?["token"] as? String,
           !token.isEmpty {
            return token
        }
        for key in ["continuationItemRenderer", "continuationEndpoint", "commandExecutorCommand",
                    "commands", "contents", "continuationItems", "continuationContents", "button"] {
            guard let value = dictionary[key] else { continue }
            if let token = continuationToken(in: value, depth: depth + 1) {
                return token
            }
        }
        return nil
    }
}
