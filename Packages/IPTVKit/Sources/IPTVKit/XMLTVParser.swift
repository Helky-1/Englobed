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

    /// Index programmes par id XMLTV (`programme@channel`), triés, fenêtre upcoming bornée.
    public static func indexByXMLTVChannel(
        _ entries: [IPTVEPGEntry],
        limit: Int = 16,
        now: Date = Date()
    ) -> [String: [IPTVEPGEntry]] {
        var byXMLTV: [String: [IPTVEPGEntry]] = [:]
        byXMLTV.reserveCapacity(min(entries.count / 4, 8_192))
        for entry in entries where entry.end > now {
            let key = entry.channelId.lowercased()
            byXMLTV[key, default: []].append(entry)
        }
        for key in byXMLTV.keys {
            let sorted = byXMLTV[key]!.sorted { $0.start < $1.start }
            byXMLTV[key] = Array(sorted.prefix(limit))
        }
        return byXMLTV
    }

    /// Jointure index XMLTV → ids locaux chaînes (`tvg-id` / nom), pour un sous-ensemble.
    public static func mapIndex(
        _ byXMLTV: [String: [IPTVEPGEntry]],
        to channels: [IPTVChannel]
    ) -> [String: [IPTVEPGEntry]] {
        guard !byXMLTV.isEmpty, !channels.isEmpty else { return [:] }
        var byChannelId: [String: [IPTVEPGEntry]] = [:]
        byChannelId.reserveCapacity(channels.count)
        for channel in channels {
            let epgKey = (channel.epgChannelId ?? channel.id).lowercased()
            let list = byXMLTV[epgKey]
                ?? byXMLTV[channel.name.foldingForMatch()]
                ?? byXMLTV.first { $0.key.caseInsensitiveCompare(channel.id) == .orderedSame }?.value
            guard let list, !list.isEmpty else { continue }
            byChannelId[channel.id] = list.map { entry in
                IPTVEPGEntry(
                    id: entry.id,
                    channelId: channel.id,
                    title: entry.title,
                    start: entry.start,
                    end: entry.end,
                    summary: entry.summary
                )
            }
        }
        return byChannelId
    }

    /// Jointure programmes ↔ chaînes par `tvg-id`, sinon nom (insensible casse / accents).
    public static func match(
        entries: [IPTVEPGEntry],
        to channels: [IPTVChannel]
    ) -> [String: [IPTVEPGEntry]] {
        var byXMLTV: [String: [IPTVEPGEntry]] = [:]
        byXMLTV.reserveCapacity(min(entries.count / 4, 8_192))
        for entry in entries {
            byXMLTV[entry.channelId.lowercased(), default: []].append(entry)
        }
        for key in byXMLTV.keys {
            byXMLTV[key]?.sort { $0.start < $1.start }
        }
        return mapIndex(byXMLTV, to: channels)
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
