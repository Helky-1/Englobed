import Foundation

/// Fenêtre et filtre appliqués pendant le parse XMLTV (pas après coup).
public struct XMLTVParseOptions: Sendable {
    /// Ids XMLTV en minuscules. `nil` conserve toutes les chaînes.
    public var wantedChannelIds: Set<String>?
    /// Noms de chaînes catalogue déjà normalisés. `nil` = pas de filtre par nom.
    public var wantedNames: Set<String>?
    public var now: Date
    public var pastTolerance: TimeInterval
    public var horizon: TimeInterval
    public var maxProgrammesPerChannel: Int

    public init(
        wantedChannelIds: Set<String>? = nil,
        wantedNames: Set<String>? = nil,
        now: Date = Date(),
        pastTolerance: TimeInterval = 0,
        horizon: TimeInterval = 36 * 3600,
        maxProgrammesPerChannel: Int = 24
    ) {
        self.wantedChannelIds = wantedChannelIds
        self.wantedNames = wantedNames
        self.now = now
        self.pastTolerance = pastTolerance
        self.horizon = horizon
        self.maxProgrammesPerChannel = maxProgrammesPerChannel
    }
}

struct XMLTVIndexedParse: Sendable {
    var index: [String: [IPTVEPGEntry]]
    var directory: XMLTVChannelDirectory
    /// Fichier illisible ou XML sans aucun programme valide (erreur de parse).
    var hardFailed: Bool
}

/// Comment une chaîne a été jointée au guide (pour rapport + cache).
enum XMLTVEPGMatchKind: Sendable, Equatable {
    case epgId
    case localId
    case name
    case unmatched
}

/// Parseur XMLTV tolérant : programmes malformés ignorés, le reste déjà lu est conservé.
public enum XMLTVParser {
    public static func parse(_ data: Data) -> [IPTVEPGEntry] {
        let delegate = XMLTVDelegate(options: nil)
        let xml = XMLParser(data: data)
        xml.delegate = delegate
        xml.shouldProcessNamespaces = false
        xml.parse()
        return delegate.entries
    }

    public static func parse(string: String) -> [IPTVEPGEntry] {
        guard let data = string.data(using: .utf8) else { return [] }
        return parse(data)
    }

    /// Lit le fichier en flux et filtre dans le delegate (fenêtre, chaînes, plafond).
    /// Clé = id XMLTV en minuscules.
    public static func parse(contentsOf fileURL: URL, options: XMLTVParseOptions) -> [String: [IPTVEPGEntry]] {
        parseIndexed(contentsOf: fileURL, options: options).index
    }

    static func parseIndexed(contentsOf fileURL: URL, options: XMLTVParseOptions) -> XMLTVIndexedParse {
        guard let stream = InputStream(url: fileURL) else {
            return XMLTVIndexedParse(index: [:], directory: .empty, hardFailed: true)
        }
        stream.open()
        defer { stream.close() }
        if stream.streamStatus == .error {
            return XMLTVIndexedParse(index: [:], directory: .empty, hardFailed: true)
        }
        let delegate = XMLTVDelegate(options: options)
        let xml = XMLParser(stream: stream)
        xml.delegate = delegate
        xml.shouldProcessNamespaces = false
        let ok = xml.parse()
        let index = delegate.filteredIndex
        let hardFailed = index.isEmpty && (!ok || delegate.sawError)
        return XMLTVIndexedParse(index: index, directory: delegate.builtDirectory, hardFailed: hardFailed)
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

    /// Résout la clé XMLTV pour une chaîne (cascade O(1), sans scan).
    /// 1. `epgChannelId` non vide → minuscule exacte ;
    /// 2. `channel.id` sans suffixe `#n` ;
    /// 3. `apiStreamId` / `streamId` si distinct de (2) ;
    /// 4. nom normalisé → `idByNormalizedName` ;
    /// 5. rien.
    static func resolveMatchKey(
        for channel: IPTVChannel,
        in byXMLTV: [String: [IPTVEPGEntry]],
        directory: XMLTVChannelDirectory
    ) -> (key: String?, kind: XMLTVEPGMatchKind) {
        if let epg = channel.epgChannelId?.trimmingCharacters(in: .whitespacesAndNewlines), !epg.isEmpty {
            let key = epg.lowercased()
            if byXMLTV[key] != nil {
                return (key, .epgId)
            }
        }
        let localBase = channel.id.strippingDuplicateSuffix().trimmingCharacters(in: .whitespacesAndNewlines)
        if !localBase.isEmpty {
            let key = localBase.lowercased()
            if byXMLTV[key] != nil {
                return (key, .localId)
            }
        }
        let streamBase = channel.apiStreamId.strippingDuplicateSuffix()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !streamBase.isEmpty, streamBase.caseInsensitiveCompare(localBase) != .orderedSame {
            let key = streamBase.lowercased()
            if byXMLTV[key] != nil {
                return (key, .localId)
            }
        }
        let norm = IPTVChannelNameNormalizer.normalize(channel.name)
        if !norm.isEmpty, let xmltvId = directory.idByNormalizedName[norm] {
            let key = xmltvId.lowercased()
            if byXMLTV[key] != nil {
                return (key, .name)
            }
        }
        return (nil, .unmatched)
    }

    /// Jointure index XMLTV → ids locaux. `matchKeyByChannelId` mémorise le résultat (y compris nil).
    public static func mapIndex(
        _ byXMLTV: [String: [IPTVEPGEntry]],
        to channels: [IPTVChannel],
        directory: XMLTVChannelDirectory = .empty,
        matchKeyByChannelId: inout [String: String?]
    ) -> [String: [IPTVEPGEntry]] {
        guard !byXMLTV.isEmpty, !channels.isEmpty else { return [:] }
        var byChannelId: [String: [IPTVEPGEntry]] = [:]
        byChannelId.reserveCapacity(channels.count)
        for channel in channels {
            let xmltvKey: String?
            if let cached = matchKeyByChannelId[channel.id] {
                xmltvKey = cached
            } else {
                let resolved = resolveMatchKey(for: channel, in: byXMLTV, directory: directory)
                matchKeyByChannelId[channel.id] = resolved.key
                xmltvKey = resolved.key
            }
            guard let xmltvKey, let list = byXMLTV[xmltvKey], !list.isEmpty else { continue }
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

    /// Compat : jointure sans cache (dictionnaire local jetable).
    public static func mapIndex(
        _ byXMLTV: [String: [IPTVEPGEntry]],
        to channels: [IPTVChannel],
        directory: XMLTVChannelDirectory = .empty
    ) -> [String: [IPTVEPGEntry]] {
        var cache: [String: String?] = [:]
        return mapIndex(byXMLTV, to: channels, directory: directory, matchKeyByChannelId: &cache)
    }

    /// Rapport de jointure (comptes + échantillon). Met à jour `matchKeyByChannelId`.
    public static func matchReport(
        channels: [IPTVChannel],
        byXMLTV: [String: [IPTVEPGEntry]],
        directory: XMLTVChannelDirectory,
        matchKeyByChannelId: inout [String: String?]
    ) -> IPTVEPGMatchReport {
        var byEPG = 0
        var byLocal = 0
        var byName = 0
        var unmatched = 0
        var samples: [String] = []
        for channel in channels {
            let kind: XMLTVEPGMatchKind
            if let cached = matchKeyByChannelId[channel.id] {
                if let key = cached, byXMLTV[key] != nil {
                    kind = resolveMatchKey(for: channel, in: byXMLTV, directory: directory).kind
                } else {
                    kind = .unmatched
                }
            } else {
                let resolved = resolveMatchKey(for: channel, in: byXMLTV, directory: directory)
                matchKeyByChannelId[channel.id] = resolved.key
                kind = resolved.kind
            }
            switch kind {
            case .epgId: byEPG += 1
            case .localId: byLocal += 1
            case .name: byName += 1
            case .unmatched:
                unmatched += 1
                if samples.count < 10 { samples.append(channel.name) }
            }
        }
        return IPTVEPGMatchReport(
            total: channels.count,
            matchedByEPGId: byEPG,
            matchedByName: byName,
            matchedByLocalId: byLocal,
            unmatched: unmatched,
            sampleUnmatchedNames: samples
        )
    }

    /// Jointure programmes ↔ chaînes par `tvg-id`, sinon nom (via directory vide = pas de repli nom).
    public static func match(
        entries: [IPTVEPGEntry],
        to channels: [IPTVChannel],
        directory: XMLTVChannelDirectory = .empty
    ) -> [String: [IPTVEPGEntry]] {
        var byXMLTV: [String: [IPTVEPGEntry]] = [:]
        byXMLTV.reserveCapacity(min(entries.count / 4, 8_192))
        for entry in entries {
            byXMLTV[entry.channelId.lowercased(), default: []].append(entry)
        }
        for key in byXMLTV.keys {
            byXMLTV[key]?.sort { $0.start < $1.start }
        }
        return mapIndex(byXMLTV, to: channels, directory: directory)
    }
}

private final class XMLTVDelegate: NSObject, XMLParserDelegate {
    /// Document entier, ordre du fichier — uniquement pour `parse(_:)` / `parse(string:)`.
    private(set) var entries: [IPTVEPGEntry] = []
    private(set) var filteredIndex: [String: [IPTVEPGEntry]] = [:]
    private(set) var sawError = false

    private let options: XMLTVParseOptions?
    /// Ids voulus élargis au fil des `<channel>` matchés par nom. `nil` = pas de filtre id.
    private var expandedWantedIds: Set<String>?
    private var currentChannel: String?
    private var currentStart: Date?
    private var currentEnd: Date?
    private var currentTitle: String?
    private var currentDesc: String?
    private var buffer = ""
    private var inTitle = false
    private var inDesc = false
    private var skipping = false

    private var inChannelElement = false
    private var channelElementId: String?
    private var channelDisplayNames: [String] = []
    private var inDisplayName = false
    private var idByNormalizedName: [String: String] = [:]
    private var directoryIds: Set<String> = []

    init(options: XMLTVParseOptions?) {
        self.options = options
        if let ids = options?.wantedChannelIds {
            self.expandedWantedIds = ids
        } else if options?.wantedNames != nil {
            self.expandedWantedIds = []
        } else {
            self.expandedWantedIds = nil
        }
        if let count = options?.wantedChannelIds?.count {
            filteredIndex.reserveCapacity(min(count, 8_192))
        }
    }

    var builtDirectory: XMLTVChannelDirectory {
        XMLTVChannelDirectory(idByNormalizedName: idByNormalizedName, ids: directoryIds)
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        buffer = ""
        switch elementName.lowercased() {
        case "channel":
            inChannelElement = true
            channelElementId = attributeDict["id"]
            channelDisplayNames = []
            inDisplayName = false
        case "display-name":
            inDisplayName = inChannelElement
        case "programme":
            inTitle = false
            inDesc = false
            currentTitle = nil
            currentDesc = nil
            currentChannel = attributeDict["channel"]
            currentStart = XMLTVDate.parse(attributeDict["start"])
            currentEnd = XMLTVDate.parse(attributeDict["stop"] ?? attributeDict["end"])
            skipping = shouldSkipCurrentProgramme()
        case "title":
            inTitle = !skipping
        case "desc", "description":
            inDesc = !skipping
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inDisplayName {
            if !string.isEmpty { buffer += string }
            return
        }
        guard !skipping, inTitle || inDesc, !string.isEmpty else { return }
        if inDesc, buffer.count >= Self.summaryLimit { return }
        if inTitle, buffer.count >= 512 { return }
        buffer += string
        if inDesc, buffer.count > Self.summaryLimit {
            buffer = String(buffer.prefix(Self.summaryLimit))
        }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard let string = String(data: CDATABlock, encoding: .utf8) ?? String(data: CDATABlock, encoding: .isoLatin1) else {
            return
        }
        self.parser(parser, foundCharacters: string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch elementName.lowercased() {
        case "display-name":
            if inDisplayName {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { channelDisplayNames.append(text) }
            }
            inDisplayName = false
        case "channel":
            finalizeChannelElement()
            inChannelElement = false
            channelElementId = nil
            channelDisplayNames = []
        case "title":
            if inTitle {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { currentTitle = text }
            }
            inTitle = false
        case "desc", "description":
            if inDesc {
                currentDesc = Self.clippedSummary(buffer)
            }
            inDesc = false
        case "programme":
            if !skipping {
                appendCurrentProgramme()
            }
            skipping = false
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

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        sawError = true
    }

    private func finalizeChannelElement() {
        let rawId = channelElementId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !rawId.isEmpty else { return }
        let idLower = rawId.lowercased()
        var retainedAnyName = false
        for name in channelDisplayNames {
            let norm = IPTVChannelNameNormalizer.normalize(name)
            guard !norm.isEmpty, shouldKeepName(channelIdLower: idLower, normalizedName: norm) else { continue }
            if idByNormalizedName[norm] == nil {
                idByNormalizedName[norm] = rawId
            }
            retainedAnyName = true
        }
        let keepId = shouldKeepChannelId(idLower) || retainedAnyName
        if keepId {
            directoryIds.insert(idLower)
            if expandedWantedIds != nil {
                expandedWantedIds?.insert(idLower)
            }
        }
    }

    private func shouldKeepChannelId(_ idLower: String) -> Bool {
        guard let options else { return true }
        if options.wantedChannelIds == nil, options.wantedNames == nil { return true }
        if let wanted = options.wantedChannelIds, wanted.contains(idLower) { return true }
        return false
    }

    private func shouldKeepName(channelIdLower: String, normalizedName: String) -> Bool {
        guard let options else { return true }
        if options.wantedChannelIds == nil, options.wantedNames == nil { return true }
        if let wanted = options.wantedChannelIds, wanted.contains(channelIdLower) { return true }
        if let names = options.wantedNames, names.contains(normalizedName) { return true }
        return false
    }

    private func shouldSkipCurrentProgramme() -> Bool {
        guard let options else { return false }
        guard let channel = currentChannel?.trimmingCharacters(in: .whitespacesAndNewlines), !channel.isEmpty else {
            return true
        }
        if let wanted = expandedWantedIds, !wanted.contains(channel.lowercased()) {
            return true
        }
        if options.maxProgrammesPerChannel <= 0 { return true }
        let earliest = options.now.addingTimeInterval(-options.pastTolerance)
        if let end = currentEnd, end <= earliest { return true }
        if let start = currentStart, start >= options.now.addingTimeInterval(options.horizon) {
            return true
        }
        return false
    }

    private func appendCurrentProgramme() {
        guard let channel = currentChannel?.trimmingCharacters(in: .whitespacesAndNewlines), !channel.isEmpty,
              let start = currentStart, let end = currentEnd, end > start else { return }
        let entry = IPTVEPGEntry(
            id: "\(channel)-\(Int(start.timeIntervalSince1970))",
            channelId: channel,
            title: currentTitle ?? "Programme",
            start: start,
            end: end,
            summary: currentDesc
        )
        if let options {
            insertBounded(entry, maxCount: options.maxProgrammesPerChannel)
        } else {
            entries.append(entry)
        }
    }

    /// Insertion triée par `start`. Au-delà du plafond, le programme le plus tardif est écarté.
    private func insertBounded(_ entry: IPTVEPGEntry, maxCount: Int) {
        guard maxCount > 0 else { return }
        let key = entry.channelId.lowercased()
        var list = filteredIndex[key] ?? []
        if list.count >= maxCount, let last = list.last, entry.start >= last.start {
            return
        }
        var low = 0
        var high = list.count
        while low < high {
            let mid = (low + high) / 2
            if list[mid].start <= entry.start {
                low = mid + 1
            } else {
                high = mid
            }
        }
        list.insert(entry, at: low)
        if list.count > maxCount {
            list.removeLast()
        }
        filteredIndex[key] = list
    }

    private static let summaryLimit = 280

    private static func clippedSummary(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.count <= summaryLimit { return text }
        return String(text.prefix(summaryLimit))
    }
}

enum XMLTVDate {
    /// `yyyyMMddHHmmss` ou `yyyyMMddHHmm`, décalage optionnel. Sans décalage → UTC.
    static func parse(_ raw: String?) -> Date? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if looksLikeDashedDate(text) {
            let normalized = text
                .replacingOccurrences(of: "T", with: " ")
                .replacingOccurrences(of: "t", with: " ")
            return parseDashed(normalized)
        }
        let compact = text
            .replacingOccurrences(of: "T", with: "")
            .replacingOccurrences(of: "t", with: "")
        return parseCompact(compact)
    }

    private static func looksLikeDashedDate(_ text: String) -> Bool {
        guard text.count >= 10 else { return false }
        let chars = Array(text.prefix(10))
        return chars[4] == "-" && chars[7] == "-"
    }

    private static func parseCompact(_ text: String) -> Date? {
        var index = text.startIndex
        var digits = ""
        while index < text.endIndex, digits.count < 14, isASCIIDigit(text[index]) {
            digits.append(text[index])
            index = text.index(after: index)
        }
        guard digits.count == 12 || digits.count == 14 else { return nil }
        let rest = text[index...].trimmingCharacters(in: .whitespacesAndNewlines)
        let offset: Int
        if rest.isEmpty || rest == "Z" || rest == "z" {
            offset = 0
        } else if let seconds = offsetSeconds(rest) {
            offset = seconds
        } else {
            return nil
        }
        return epoch(digits: digits, offsetSeconds: offset)
    }

    /// Repli `yyyy-MM-dd HH:mm:ss` (UTC). `Z` final accepté.
    private static func parseDashed(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 19 else { return nil }
        let chars = Array(trimmed.prefix(19))
        guard chars[4] == "-", chars[7] == "-", chars[10] == " ", chars[13] == ":", chars[16] == ":" else {
            return nil
        }
        guard let year = number(chars, start: 0, length: 4),
              let month = number(chars, start: 5, length: 2),
              let day = number(chars, start: 8, length: 2),
              let hour = number(chars, start: 11, length: 2),
              let minute = number(chars, start: 14, length: 2),
              let second = number(chars, start: 17, length: 2) else { return nil }
        if trimmed.count > 19 {
            let rest = trimmed.dropFirst(19).trimmingCharacters(in: .whitespacesAndNewlines)
            guard rest.isEmpty || rest == "Z" || rest == "z" else { return nil }
        }
        let digits = String(format: "%04d%02d%02d%02d%02d%02d", year, month, day, hour, minute, second)
        return epoch(digits: digits, offsetSeconds: 0)
    }

    private static func epoch(digits: String, offsetSeconds offset: Int) -> Date? {
        guard digits.count == 12 || digits.count == 14,
              let year = Int(digits.prefix(4)),
              let month = Int(digits.dropFirst(4).prefix(2)),
              let day = Int(digits.dropFirst(6).prefix(2)),
              let hour = Int(digits.dropFirst(8).prefix(2)),
              let minute = Int(digits.dropFirst(10).prefix(2)),
              (1...9999).contains(year),
              (1...12).contains(month),
              (0...23).contains(hour),
              (0...59).contains(minute) else { return nil }
        let second: Int
        if digits.count == 14 {
            guard let parsed = Int(digits.dropFirst(12).prefix(2)), (0...59).contains(parsed) else { return nil }
            second = parsed
        } else {
            second = 0
        }
        guard (1...daysInMonth(year: year, month: month)).contains(day) else { return nil }
        let days = daysFromCivil(year: year, month: month, day: day)
        let utc = days * 86_400 + hour * 3_600 + minute * 60 + second - offset
        return Date(timeIntervalSince1970: TimeInterval(utc))
    }

    /// Howard Hinnant, jours civils depuis 1970-01-01 (division vers zéro).
    private static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        var y = year
        if month <= 2 { y -= 1 }
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2:
            let leap = year % 400 == 0 || (year % 4 == 0 && year % 100 != 0)
            return leap ? 29 : 28
        default:
            return 0
        }
    }

    private static func offsetSeconds(_ offset: String) -> Int? {
        let compact = offset.replacingOccurrences(of: ":", with: "")
        guard compact.count == 5 else { return nil }
        let signChar = compact[compact.startIndex]
        guard signChar == "+" || signChar == "-" else { return nil }
        let digits = compact.dropFirst()
        guard digits.allSatisfy(Self.isASCIIDigit),
              let hours = Int(digits.prefix(2)),
              let minutes = Int(digits.suffix(2)),
              (0...23).contains(hours),
              (0...59).contains(minutes) else { return nil }
        let magnitude = hours * 3600 + minutes * 60
        return signChar == "-" ? -magnitude : magnitude
    }

    private static func number(_ chars: [Character], start: Int, length: Int) -> Int? {
        guard start >= 0, start + length <= chars.count else { return nil }
        var value = 0
        for offset in 0..<length {
            let char = chars[start + offset]
            guard isASCIIDigit(char), let digit = char.wholeNumberValue else { return nil }
            value = value * 10 + digit
        }
        return value
    }

    private static func isASCIIDigit(_ char: Character) -> Bool {
        char >= "0" && char <= "9"
    }
}

private extension String {
    /// Retire un suffixe de dédoublonnage `#n` (`10#2` → `10`).
    func strippingDuplicateSuffix() -> String {
        guard let hash = lastIndex(of: "#") else { return self }
        let after = self[index(after: hash)...]
        guard !after.isEmpty, after.allSatisfy(\.isNumber) else { return self }
        return String(self[..<hash])
    }
}
