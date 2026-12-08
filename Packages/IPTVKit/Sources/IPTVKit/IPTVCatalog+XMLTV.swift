import Foundation

extension IPTVCatalogService {
    func fetchEPG(
        for snapshot: IPTVCatalogSnapshot,
        prefer: [String],
        force: Bool
    ) async -> [String: [IPTVEPGEntry]] {
        await joinXMLTV(
            channels: snapshot.channels,
            preferring: prefer,
            limit: Self.maxProgrammesPerChannel,
            force: force
        )
    }

    /// Jointure locale. `limit` est plafonné par `maxProgrammesPerChannel` ; l’index en garde déjà autant.
    func joinXMLTV(
        channels explicitChannels: [IPTVChannel]? = nil,
        preferring preferIds: [String],
        limit: Int,
        force: Bool = false
    ) async -> [String: [IPTVEPGEntry]] {
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        guard let index = await ensureXMLTVIndex(force: force) else { return [:] }
        let channels = explicitChannels ?? cached?.channels ?? []
        let preferSet = Set(preferIds)
        let subset: [IPTVChannel]
        if preferSet.isEmpty {
            guard credentials.kind == .m3u else { return [:] }
            subset = Array(channels.prefix(Self.maxCachedEPGChannels))
        } else {
            subset = channels.filter { preferSet.contains($0.id) || preferSet.contains($0.apiStreamId) }
        }
        guard !subset.isEmpty else { return [:] }
        let matched = Self.pruneUpcoming(
            XMLTVParser.mapIndex(
                index,
                to: subset,
                directory: xmltvDirectory,
                matchKeyByChannelId: &matchKeyByChannelId
            ),
            limit: capped
        )
        AppLog.info("iptv", "xmltv jointure chaines=\(matched.count)")
        let keys = preferSet.isEmpty ? Set(subset.map(\.id)) : preferSet
        return Self.remapEPGKeys(matched, channels: subset, prefer: keys)
    }
    /// Rapport de jointure EPG (nil si pas de guide / catalogue).
    public func epgMatchReport() async -> IPTVEPGMatchReport? {
        guard let index = xmltvByEPGId, let channels = cached?.channels else { return nil }
        return XMLTVParser.matchReport(
            channels: channels,
            byXMLTV: index,
            directory: xmltvDirectory,
            matchKeyByChannelId: &matchKeyByChannelId
        )
    }

    /// Échéance du backoff XMLTV (`nil` si aucun échec en cours).
    public func xmltvRetryNotBefore() -> Date? {
        retryBackoff.notBefore
    }

    /// Minutes restantes du backoff XMLTV (`nil` si aucun échec en cours).
    public func xmltvRetryMinutesRemaining(now: Date = Date()) -> Int? {
        retryBackoff.retryMinutesRemaining(now: now)
    }

    /// `true` si un index XMLTV est déjà en mémoire (même périmé / en backoff).
    public func hasXMLTVIndex() -> Bool {
        xmltvByEPGId != nil
    }

    /// Tous les appelants concurrents attendent le même `Task`. Seul ce Task commit l’index.
    func ensureXMLTVIndex(force: Bool = false) async -> [String: [IPTVEPGEntry]]? {
        let now = Date()
        if !force, let xmltvByEPGId, !epgPolicy.shouldRefresh(now: now, force: false, foregroundResume: false) {
            return xmltvByEPGId
        }
        if retryBackoff.shouldSkip(now: now, force: force) {
            return xmltvByEPGId
        }
        if let xmltvIndexTask {
            return await xmltvIndexTask.value
        }
        let generation = xmltvLoadGeneration
        let task = Task<[String: [IPTVEPGEntry]]?, Never> {
            await self.runXMLTVIndexLoad(force: force, generation: generation)
        }
        xmltvIndexTask = task
        defer {
            if xmltvLoadGeneration == generation {
                xmltvIndexTask = nil
            }
        }
        return await task.value
    }

    func runXMLTVIndexLoad(force: Bool, generation: UInt64) async -> [String: [IPTVEPGEntry]]? {
        if generation != xmltvLoadGeneration { return xmltvByEPGId }
        guard cached != nil else { return nil }
        let now = Date()
        let fileURL: URL
        let fetchedAt: Date
        if !force, let hit = diskCache.loadIfFresh(now: now) {
            fileURL = hit.fileURL
            fetchedAt = hit.fetchedAt
        } else {
            let downloaded = await Self.downloadXMLTVFile(
                kind: credentials.kind,
                credentials: credentials,
                playlistTvgURL: playlistTvgURL,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                epgGate: epgGate,
                xtream: xtream,
                destination: diskCache.xmltvFileURL
            )
            guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
            guard let downloaded, diskCache.noteStoredFile(fetchedAt: now) else {
                retryBackoff.recordFailure(now: Date())
                return xmltvByEPGId
            }
            fileURL = downloaded
            fetchedAt = now
        }

        guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
        let options = XMLTVParseOptions(
            wantedChannelIds: resolvedWantedChannelIds(),
            wantedNames: resolvedWantedNames(),
            now: now,
            pastTolerance: 0,
            horizon: 36 * 3600,
            maxProgrammesPerChannel: Self.maxProgrammesPerChannel
        )
        let started = Date()
        let parsed = await Task.detached(priority: .utility) { () -> XMLTVIndexedParse in
            let parseURL: URL
            do {
                let prepared = try IPTVDecompress.gunzipIfNeeded(fileURL: fileURL)
                if prepared != fileURL {
                    do {
                        try IPTVEPGDiskCache.moveReplacement(from: prepared, to: fileURL)
                        parseURL = fileURL
                    } catch {
                        parseURL = prepared
                    }
                } else {
                    parseURL = fileURL
                }
            } catch {
                return XMLTVIndexedParse(index: [:], directory: .empty, hardFailed: true)
            }
            defer {
                if parseURL != fileURL {
                    try? FileManager.default.removeItem(at: parseURL)
                }
            }
            return XMLTVParser.parseIndexed(contentsOf: parseURL, options: options)
        }.value
        let elapsedMs = max(0, Int(Date().timeIntervalSince(started) * 1_000))
        let programmes = parsed.index.reduce(0) { $0 + $1.value.count }
        AppLog.info(
            "iptv",
            "xmltv parse \(elapsedMs)ms programmes=\(programmes) chaines=\(parsed.index.count)"
        )
        guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
        if parsed.hardFailed {
            diskCache.clear()
            retryBackoff.recordFailure(now: Date())
            return xmltvByEPGId
        }
        let fileSize = Self.fileByteCount(fileURL) ?? 0
        if programmes == 0, fileSize > 0 {
            let head = Self.firstBytesHex(fileURL, count: 4)
            AppLog.warning(
                "iptv",
                "xmltv 0 programme fichier non vide size=\(fileSize) head=\(head)"
            )
            retryBackoff.recordFailure(now: Date())
            return xmltvByEPGId
        }
        let bounded = Self.boundedXMLTVIndex(
            parsed.index,
            maxChannels: Self.maxXMLTVIndexChannels,
            maxProgrammesPerChannel: Self.maxProgrammesPerChannel
        )
        xmltvByEPGId = bounded
        xmltvDirectory = parsed.directory
        matchKeyByChannelId = [:]
        xmltvIndexEpoch &+= 1
        epgPolicy.markedFetched(at: fetchedAt)
        retryBackoff.recordSuccess()
        return bounded
    }

    /// Borne l’index XMLTV retenu : max clés + max programmes / clé.
    static func boundedXMLTVIndex(
        _ index: [String: [IPTVEPGEntry]],
        maxChannels: Int,
        maxProgrammesPerChannel: Int
    ) -> [String: [IPTVEPGEntry]] {
        let channelCap = max(1, maxChannels)
        let programmeCap = max(1, maxProgrammesPerChannel)
        var out: [String: [IPTVEPGEntry]] = [:]
        out.reserveCapacity(min(index.count, channelCap))
        for (key, entries) in index {
            if out.count >= channelCap { break }
            if entries.count <= programmeCap {
                out[key] = entries
            } else {
                out[key] = Array(entries.prefix(programmeCap))
            }
        }
        return out
    }
    func resolvedWantedChannelIds() -> Set<String> {
        if let wantedXMLTVChannelIds { return wantedXMLTVChannelIds }
        let built = Self.xmltvWantedChannelIds(from: cached?.channels ?? [])
        wantedXMLTVChannelIds = built
        return built
    }

    func resolvedWantedNames() -> Set<String> {
        if let wantedXMLTVNames { return wantedXMLTVNames }
        let built = Self.xmltvWantedNames(from: cached?.channels ?? [])
        wantedXMLTVNames = built
        return built
    }

    /// Ids XMLTV à conserver : `epgChannelId` non vides + ids de chaînes, une fois par catalogue.
    static func xmltvWantedChannelIds(from channels: [IPTVChannel]) -> Set<String> {
        var ids: Set<String> = []
        ids.reserveCapacity(channels.count * 2)
        for channel in channels {
            if let epg = channel.epgChannelId?.trimmingCharacters(in: .whitespacesAndNewlines), !epg.isEmpty {
                ids.insert(epg.lowercased())
            }
            let local = channel.id.strippingDuplicateSuffixForEPG()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !local.isEmpty { ids.insert(local.lowercased()) }
            let api = channel.apiStreamId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !api.isEmpty { ids.insert(api.lowercased()) }
        }
        return ids
    }

    static func xmltvWantedNames(from channels: [IPTVChannel]) -> Set<String> {
        var names: Set<String> = []
        names.reserveCapacity(channels.count)
        for channel in channels {
            let norm = IPTVChannelNameNormalizer.normalize(channel.name)
            if !norm.isEmpty { names.insert(norm) }
        }
        return names
    }

    func isAbsentFromXMLTVIndex(_ id: String) -> Bool {
        guard let index = xmltvByEPGId else { return true }
        if index[id.lowercased()] != nil { return false }
        if let cached = matchKeyByChannelId[id] {
            if let key = cached, index[key] != nil { return false }
            return true
        }
        guard let channel = channelsByLookupId[id] else { return true }
        let resolved = XMLTVParser.resolveMatchKey(for: channel, in: index, directory: xmltvDirectory)
        matchKeyByChannelId[channel.id] = resolved.key
        if channel.apiStreamId != channel.id {
            matchKeyByChannelId[channel.apiStreamId] = resolved.key
        }
        return resolved.key == nil
    }
    static func fileByteCount(_ url: URL) -> Int? {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize { return size }
        guard let raw = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] else { return nil }
        if let number = raw as? NSNumber { return number.intValue }
        if let int = raw as? Int { return int }
        return nil
    }

    static func firstBytesHex(_ url: URL, count: Int) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url),
              let data = try? handle.read(upToCount: count) else {
            return ""
        }
        try? handle.close()
        return data.map { String(format: "%02x", $0) }.joined()
    }

    /// Ré-expose l’EPG sous les clés demandées (`id` et/ou `apiStreamId`) pour le remap store.
    static func remapEPGKeys(
        _ matched: [String: [IPTVEPGEntry]],
        channels: [IPTVChannel],
        prefer: Set<String>
    ) -> [String: [IPTVEPGEntry]] {
        var result: [String: [IPTVEPGEntry]] = [:]
        for channel in channels {
            guard let list = matched[channel.id], !list.isEmpty else { continue }
            if prefer.contains(channel.id) {
                result[channel.id] = list
            }
            if prefer.contains(channel.apiStreamId) {
                result[channel.apiStreamId] = list.map { entry in
                    IPTVEPGEntry(
                        id: entry.id,
                        channelId: channel.apiStreamId,
                        title: entry.title,
                        start: entry.start,
                        end: entry.end,
                        summary: entry.summary
                    )
                }
            }
        }
        return result
    }
    /// Réseau seul : le parse n’est pas dans ce créneau. Le gate est relâché avant le retour.
    static func downloadXMLTVFile(
        kind: IPTVSourceKind,
        credentials: IPTVCredentials,
        playlistTvgURL: URL?,
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        epgGate: IPTVEPGFetchGate,
        xtream: XtreamClient?,
        destination: URL
    ) async -> URL? {
        switch kind {
        case .xtream:
            guard xtream != nil else { return nil }
        case .m3u:
            guard m3uXMLTVURL(credentials: credentials, playlistTvgURL: playlistTvgURL) != nil else { return nil }
        }
        await epgGate.acquire()
        let saved: URL?
        switch kind {
        case .xtream:
            saved = await downloadXtreamXMLTV(xtream: xtream)
        case .m3u:
            saved = await downloadM3UXMLTV(
                credentials: credentials,
                playlistTvgURL: playlistTvgURL,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                destination: destination
            )
        }
        await epgGate.release()
        return saved
    }

    static func downloadXtreamXMLTV(xtream: XtreamClient?) async -> URL? {
        guard let xtream else { return nil }
        do {
            _ = try await xtream.authenticate()
            return try await xtream.xmltvDownload()
        } catch {
            return nil
        }
    }

    static func downloadM3UXMLTV(
        credentials: IPTVCredentials,
        playlistTvgURL: URL?,
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        destination: URL
    ) async -> URL? {
        guard let url = m3uXMLTVURL(credentials: credentials, playlistTvgURL: playlistTvgURL) else { return nil }
        do {
            guard await breaker.allowRequest() else { return nil }
            await rateLimiter.waitIfNeeded(host: url.host ?? "iptv")
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            let (tempURL, response) = try await session.download(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let retryAfter = IPTVStreamBanSignal.retryAfter(from: response)
            if IPTVStreamBanSignal.isImmediateTripStatus(status) || !(200..<300).contains(status) {
                try? FileManager.default.removeItem(at: tempURL)
                await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
                return nil
            }
            do {
                try IPTVEPGDiskCache.moveReplacement(from: tempURL, to: destination)
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                await breaker.recordFailure(statusCode: status, retryAfter: nil)
                return nil
            }
            await breaker.recordSuccess()
            return destination
        } catch {
            return nil
        }
    }

    static func m3uXMLTVURL(credentials: IPTVCredentials, playlistTvgURL: URL?) -> URL? {
        if let raw = credentials.epgURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return URL(string: raw)
        }
        return playlistTvgURL
    }
}
