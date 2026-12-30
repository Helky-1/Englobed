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

private extension String {
    /// Retire un suffixe de dédoublonnage `#n` (`10#2` → `10`).
    func strippingDuplicateSuffix() -> String {
        guard let hash = lastIndex(of: "#") else { return self }
        let after = self[index(after: hash)...]
        guard !after.isEmpty, after.allSatisfy(\.isNumber) else { return self }
        return String(self[..<hash])
    }
}
