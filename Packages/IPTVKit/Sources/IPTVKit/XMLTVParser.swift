import Foundation

/// Parseur XMLTV tolérant (annexe B.2) : programmes malformés ignorés.
public enum XMLTVParser {
    public static func parse(_ data: Data) -> [IPTVEPGEntry] {
        let parser = XMLTVDelegate()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.shouldProcessNamespaces = false
        xml.parse()
        return parser.entries
    }

    public static func parse(string: String) -> [IPTVEPGEntry] {
        guard let data = string.data(using: .utf8) else { return [] }
        return parse(data)
    }

    /// Jointure programmes ↔ chaînes par `tvg-id`, sinon nom (insensible casse / accents).
    public static func match(
        entries: [IPTVEPGEntry],
        to channels: [IPTVChannel]
    ) -> [String: [IPTVEPGEntry]] {
        var byChannelId: [String: [IPTVEPGEntry]] = [:]
        let byEPGId = Dictionary(channels.compactMap { ch -> (String, String)? in
            guard let epg = ch.epgChannelId ?? (ch.id.contains(".") || ch.id.contains("-") ? ch.id : nil),
                  !epg.isEmpty else { return nil }
            return (epg.lowercased(), ch.id)
        }, uniquingKeysWith: { first, _ in first })
        let byName: [String: String] = Dictionary(
            channels.map { ($0.name.foldingForMatch(), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )

        for entry in entries {
            let key = entry.channelId.lowercased()
            let mapped = byEPGId[key]
                ?? byName[key.foldingForMatch()]
                ?? channels.first(where: { $0.id.caseInsensitiveCompare(entry.channelId) == .orderedSame })?.id
            guard let channelId = mapped else { continue }
            var list = byChannelId[channelId] ?? []
            list.append(
                IPTVEPGEntry(
                    id: entry.id,
                    channelId: channelId,
                    title: entry.title,
                    start: entry.start,
                    end: entry.end,
                    summary: entry.summary
                )
            )
            byChannelId[channelId] = list
        }
        for key in byChannelId.keys {
            byChannelId[key]?.sort { $0.start < $1.start }
        }
        return byChannelId
    }
}

private final class XMLTVDelegate: NSObject, XMLParserDelegate {
    var entries: [IPTVEPGEntry] = []
    private var currentChannel: String?
    private var currentStart: Date?
    private var currentEnd: Date?
    private var currentTitle: String?
    private var currentDesc: String?
    private var buffer = ""
    private var inTitle = false
    private var inDesc = false

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        buffer = ""
        switch elementName.lowercased() {
        case "programme":
            currentChannel = attributeDict["channel"]
            currentStart = XMLTVDate.parse(attributeDict["start"])
            currentEnd = XMLTVDate.parse(attributeDict["stop"] ?? attributeDict["end"])
            currentTitle = nil
            currentDesc = nil
        case "title":
            inTitle = true
        case "desc", "description":
            inDesc = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inTitle || inDesc { buffer += string }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch elementName.lowercased() {
        case "title":
            if inTitle {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { currentTitle = text }
            }
            inTitle = false
        case "desc", "description":
            if inDesc {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { currentDesc = text }
            }
            inDesc = false
        case "programme":
            if let channel = currentChannel, let start = currentStart, let end = currentEnd, end > start {
                let title = currentTitle ?? "Programme"
                entries.append(
                    IPTVEPGEntry(
                        id: "\(channel)-\(Int(start.timeIntervalSince1970))",
                        channelId: channel,
                        title: title,
                        start: start,
                        end: end,
                        summary: currentDesc
                    )
                )
            }
            currentChannel = nil
            currentStart = nil
            currentEnd = nil
            currentTitle = nil
            currentDesc = nil
        default:
            break
        }
        buffer = ""
    }
}

enum XMLTVDate {
    /// `yyyyMMddHHmmss [±HHMM|±HH:MM|Z]` ; sans décalage → UTC (B.2).
    static func parse(_ raw: String?) -> Date? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        text = text.replacingOccurrences(of: "T", with: "")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        if text.count >= 14 {
            let stamp = String(text.prefix(14))
            let rest = text.dropFirst(14).trimmingCharacters(in: .whitespaces)
            if rest.isEmpty {
                formatter.dateFormat = "yyyyMMddHHmmss"
                return formatter.date(from: stamp)
            }
            if rest == "Z" || rest == "z" {
                formatter.dateFormat = "yyyyMMddHHmmss"
                return formatter.date(from: stamp)
            }
            let offset = rest.replacingOccurrences(of: ":", with: "")
            if let seconds = offsetSeconds(offset) {
                formatter.timeZone = TimeZone(secondsFromGMT: seconds)
                formatter.dateFormat = "yyyyMMddHHmmss"
                return formatter.date(from: stamp)
            }
        }
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: text)
    }

    private static func offsetSeconds(_ offset: String) -> Int? {
        guard offset.count >= 5, (offset.first == "+" || offset.first == "-") else { return nil }
        let sign = offset.first == "-" ? -1 : 1
        let digits = offset.dropFirst()
        guard digits.count >= 4,
              let hours = Int(digits.prefix(2)),
              let minutes = Int(digits.suffix(2)) else { return nil }
        return sign * (hours * 3600 + minutes * 60)
    }
}

private extension String {
    func foldingForMatch() -> String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
