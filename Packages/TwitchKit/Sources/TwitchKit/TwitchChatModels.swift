import Foundation

public enum TwitchChatSegment: Hashable, Sendable {
    case text(String)
    case emote(name: String, url: URL)
}

public enum TwitchChatTokenizer {
    public static func segments(
        text: String,
        messageEmoteURLs: [String: URL],
        catalog: [String: URL]
    ) -> [TwitchChatSegment] {
        let punctuation = CharacterSet(charactersIn: "()[]{}<>.,!?;\"'`")
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var output: [TwitchChatSegment] = []

        for idx in words.indices {
            let token = words[idx]
            if token.isEmpty {
                if idx < words.count - 1 { output.append(.text(" ")) }
                continue
            }

            let leading = token.prefix { String($0).rangeOfCharacter(from: punctuation) != nil }
            let trailing = token.reversed().prefix { String($0).rangeOfCharacter(from: punctuation) != nil }
            let coreStart = token.index(token.startIndex, offsetBy: leading.count)
            let coreEnd = token.index(token.endIndex, offsetBy: -trailing.count)
            let core = coreStart <= coreEnd ? String(token[coreStart..<coreEnd]) : token

            if !leading.isEmpty { output.append(.text(String(leading))) }

            if let url = messageEmoteURLs[core] ?? catalog[core] {
                output.append(.emote(name: core, url: url))
            } else {
                output.append(.text(core))
            }

            if !trailing.isEmpty { output.append(.text(String(trailing.reversed()))) }
            if idx < words.count - 1 { output.append(.text(" ")) }
        }
        return output
    }

    public static func twitchEmoteURLs(from tags: [String: String], message: String) -> [String: URL] {
        guard let raw = tags["emotes"], !raw.isEmpty else { return [:] }
        var map: [String: URL] = [:]
        let utf16 = Array(message.utf16)

        for part in raw.split(separator: "/") {
            let pieces = part.split(separator: ":", maxSplits: 1)
            guard pieces.count == 2 else { continue }
            let emoteID = String(pieces[0])
            guard let url = URL(string: "https://static-cdn.jtvnw.net/emoticons/v2/\(emoteID)/default/dark/2.0")
            else { continue }

            for range in pieces[1].split(separator: ",") {
                let bounds = range.split(separator: "-")
                guard bounds.count == 2,
                      let start = Int(bounds[0]),
                      let end = Int(bounds[1]),
                      start >= 0, end >= start, end < utf16.count
                else { continue }
                let slice = Array(utf16[start...end])
                let name = String(utf16CodeUnits: slice, count: slice.count)
                guard !name.isEmpty else { continue }
                map[name] = url
            }
        }
        return map
    }
}

public struct TwitchChatMessage: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let username: String
    public let colorHex: String?
    public let text: String
    public let segments: [TwitchChatSegment]
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        username: String,
        colorHex: String?,
        text: String,
        segments: [TwitchChatSegment],
        timestamp: Date = Date()
    ) {
        self.id = id
        self.username = username
        self.colorHex = colorHex
        self.text = text
        self.segments = segments
        self.timestamp = timestamp
    }
}
