import CryptoKit
import Foundation

/// Méta live minimale pour construire le chemin CDN `index-dvr`.
public struct TwitchLiveStreamMeta: Sendable, Equatable {
    public let login: String
    public let streamID: String
    public let createdAt: Date

    public init(login: String, streamID: String, createdAt: Date) {
        self.login = login
        self.streamID = streamID
        self.createdAt = createdAt
    }

    public var createdAtSeconds: Int64 {
        Int64(createdAt.timeIntervalSince1970.rounded(.down))
    }
}

/// Anti-pub type Xtra « experimental » : lecture du VOD CDN en retard (~32 s), sans pubs live stitchées.
public enum TwitchLiveVodResolver {
    /// Retard cible derrière la fin de `index-dvr` (comme Xtra `TARGET_OFFSET_MS`).
    public static let targetOffsetSeconds: TimeInterval = 32
    /// Durée VOD minimale avant d’accepter le mode delay.
    public static let minimumVodDurationSeconds: TimeInterval = 12

    public static let vodDomains: [String] = [
        "https://vod-secure.twitch.tv",
        "https://d2e2de1etea730.cloudfront.net",
        "https://dqrpb9wgowsf5.cloudfront.net",
        "https://ds0h3roq6wcgc.cloudfront.net",
        "https://d2nvs31859zcd8.cloudfront.net",
        "https://d2aba1wr3818hz.cloudfront.net",
        "https://d3c27h4odz752x.cloudfront.net",
        "https://dgeft87wbj63p.cloudfront.net",
        "https://d1m7jfoe9zdc1j.cloudfront.net",
        "https://d3vd9lfkzbru3h.cloudfront.net",
        "https://d2vjef5jvl6bfs.cloudfront.net",
        "https://d1ymi26ma8va5x.cloudfront.net",
        "https://d1mhjrowxxagfy.cloudfront.net",
        "https://ddacn6pr5v0tl.cloudfront.net",
        "https://d3aqoihi2n8ty8.cloudfront.net",
        "https://d3fi1amfgojobc.cloudfront.net",
        "https://d3stzm2eumvgb4.cloudfront.net",
        "https://d2vi0trrdongqn.cloudfront.net", // Xtra / TwitchAdSolutions CDN list
        "https://d1ndex63qxojbr.cloudfront.net",
    ]

    /// Variantes à sonder (H.264 d’abord pour Apple TV ; `chunked` = source).
    private static let variantFolders: [(folder: String, label: String, height: Int?, bandwidth: Int)] = [
        ("1440p60", "1440p60", 1440, 8_500_000),
        ("1440p30", "1440p30", 1440, 6_500_000),
        ("1080p60", "1080p60", 1080, 6_200_000),
        ("1080p30", "1080p30", 1080, 4_500_000),
        ("720p60", "720p60", 720, 3_400_000),
        ("720p30", "720p30", 720, 2_370_000),
        ("480p30", "480p30", 480, 1_420_000),
        ("360p30", "360p30", 360, 630_000),
        ("160p30", "160p30", 160, 230_000),
        ("chunked", "Source", nil, 9_500_000),
        ("audio_only", "Audio Only", nil, 160_000),
    ]

    public static func pathSlug(login: String, streamID: String, createdAtSeconds: Int64) -> String {
        "\(login)_\(streamID)_\(createdAtSeconds)"
    }

    public static func pathHashPrefix(_ slug: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data(slug.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(20))
    }

    public static func baseDirectoryURL(domain: String, login: String, streamID: String, createdAtSeconds: Int64) -> URL? {
        let slug = pathSlug(login: login, streamID: streamID, createdAtSeconds: createdAtSeconds)
        let hash = pathHashPrefix(slug)
        let root = domain.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(root)/\(hash)_\(slug)")
    }

    public static func fetchStreamMeta(login: String) async throws -> TwitchLiveStreamMeta {
        let channel = login.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !channel.isEmpty else { throw TwitchError.notFound }

        let query = """
            query UserStream($login: String!) {
              user(login: $login) {
                login
                stream { id createdAt }
              }
            }
            """
        let payload: [String: Any] = [
            "operationName": "UserStream",
            "query": query,
            "variables": ["login": channel],
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        var request = URLRequest(url: TwitchGQLPlayback.endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        for (key, value) in TwitchGQLPlayback.streamHeaders() {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, response) = try await TwitchHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw TwitchError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        let decoded = try JSONDecoder().decode(StreamMetaEnvelope.self, from: data)
        guard let user = decoded.data?.user,
              let stream = user.stream,
              let streamID = stream.id, !streamID.isEmpty,
              let createdRaw = stream.createdAt,
              let createdAt = parseISO8601(createdRaw)
        else {
            throw TwitchError.notFound
        }
        let resolvedLogin = (user.login ?? channel).lowercased()
        return TwitchLiveStreamMeta(login: resolvedLogin, streamID: streamID, createdAt: createdAt)
    }

    public static func resolvePlayback(channelLogin: String) async throws -> TwitchPlaybackOffer {
        let meta = try await fetchStreamMeta(login: channelLogin)
        let uptime = Date().timeIntervalSince(meta.createdAt)
        guard uptime >= minimumVodDurationSeconds else {
            throw TwitchError.message("live vod not ready")
        }

        guard let found = await probeBaseDirectory(meta: meta) else {
            throw TwitchError.proxyUnavailable
        }
        let (baseDir, snippet) = found
        let duration = parseVodDurationSeconds(snippet)
        guard duration >= minimumVodDurationSeconds else {
            throw TwitchError.message("live vod too short")
        }

        let variants = await probeVariants(baseDir: baseDir)
        guard !variants.isEmpty else { throw TwitchError.proxyUnavailable }

        let masterURL = try writeMasterPlaylist(login: meta.login, streamID: meta.streamID, variants: variants)
        let qualities = variants.map(\.quality)
        let height = qualities.filter { !$0.isAudioOnly }.compactMap(\.height).max()
        return TwitchPlaybackOffer(
            masterURL: masterURL,
            qualities: qualities,
            maxVideoHeight: height,
            delivery: .vodDelay,
            httpHeaders: TwitchUsherPlaylist.streamHeaders()
        )
    }

    public static func parseVodDurationSeconds(_ body: String) -> TimeInterval {
        var totalTag: Double = 0
        var extInfSum: Double = 0
        for raw in body.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-TWITCH-TOTAL-SECS:") {
                let value = Double(line.dropFirst("#EXT-X-TWITCH-TOTAL-SECS:".count).trimmingCharacters(in: .whitespaces))
                if let value, value > 0 { totalTag = value }
            } else if line.hasPrefix("#EXTINF:") {
                let payload = line.dropFirst("#EXTINF:".count)
                let number = payload.split(separator: ",", maxSplits: 1).first.map(String.init) ?? ""
                if let value = Double(number.trimmingCharacters(in: .whitespaces)), value > 0 {
                    extInfSum += value
                }
            }
        }
        return max(totalTag, extInfSum)
    }

    // MARK: - Private

    private struct ProbedVariant {
        let folder: String
        let quality: TwitchStreamQuality
        let bandwidth: Int
        let mediaURL: URL
    }

    private static func probeBaseDirectory(meta: TwitchLiveStreamMeta) async -> (URL, String)? {
        let offsets: [Int64] = [0, -1, 1, -2, 2]
        for offset in offsets {
            let created = meta.createdAtSeconds + offset
            let hit = await withTaskGroup(of: (URL, String)?.self, returning: (URL, String)?.self) { group in
                for domain in vodDomains {
                    group.addTask {
                        guard let base = baseDirectoryURL(
                            domain: domain,
                            login: meta.login,
                            streamID: meta.streamID,
                            createdAtSeconds: created
                        ) else { return nil }
                        let chunked = base.appendingPathComponent("chunked/index-dvr.m3u8")
                        guard let body = await fetchPlaylistSnippet(chunked) else { return nil }
                        return (base, body)
                    }
                }
                for await result in group {
                    if let result {
                        group.cancelAll()
                        return result
                    }
                }
                return nil
            }
            if let hit { return hit }
        }
        return nil
    }

    private static func probeVariants(baseDir: URL) async -> [ProbedVariant] {
        await withTaskGroup(of: ProbedVariant?.self) { group in
            for spec in variantFolders {
                group.addTask {
                    let url = baseDir.appendingPathComponent("\(spec.folder)/index-dvr.m3u8")
                    guard await fetchPlaylistSnippet(url) != nil else { return nil }
                    let audio = spec.folder == "audio_only"
                    let source = spec.folder == "chunked"
                    let id: String
                    if audio { id = "audio" }
                    else if source { id = "source" }
                    else if let height = spec.height { id = "h\(height)" }
                    else { id = spec.folder }
                    let quality = TwitchStreamQuality(
                        id: id,
                        label: spec.label + (source ? " (source)" : ""),
                        height: spec.height,
                        bandwidth: spec.bandwidth,
                        playlistURL: url,
                        isSource: source && !audio,
                        isAudioOnly: audio
                    )
                    return ProbedVariant(folder: spec.folder, quality: quality, bandwidth: spec.bandwidth, mediaURL: url)
                }
            }
            var found: [ProbedVariant] = []
            for await item in group {
                if let item { found.append(item) }
            }
            return found.sorted { a, b in
                if a.quality.isAudioOnly != b.quality.isAudioOnly { return !a.quality.isAudioOnly }
                return (a.quality.height ?? (a.quality.isSource ? Int.max : 0))
                    > (b.quality.height ?? (b.quality.isSource ? Int.max : 0))
            }
        }
    }

    private static func fetchPlaylistSnippet(_ url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
        request.setValue(TwitchConfig.gqlUserAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await TwitchHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) || http.statusCode == 206,
                  let body = String(data: data, encoding: .utf8),
                  body.contains("#EXTM3U")
            else { return nil }
            return body
        } catch {
            return nil
        }
    }

    private static func writeMasterPlaylist(login: String, streamID: String, variants: [ProbedVariant]) throws -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let dir = caches.appendingPathComponent("englobed-twitch-vod", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Purge > 12 h
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for file in files {
                let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if date < cutoff { try? FileManager.default.removeItem(at: file) }
            }
        }
        let safeLogin = login.replacingOccurrences(of: "[^a-z0-9_]", with: "_", options: .regularExpression)
        let safeID = streamID.replacingOccurrences(of: "[^a-zA-Z0-9_]", with: "_", options: .regularExpression)
        let file = dir.appendingPathComponent("master_\(safeLogin)_\(safeID).m3u8")
        var body = "#EXTM3U\n"
        for (index, variant) in variants.enumerated() {
            let q = variant.quality
            body += "#EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID=\"\(variant.folder)\",NAME=\"\(q.label)\",AUTOSELECT=YES,DEFAULT=\(index == 0 ? "YES" : "NO")\n"
            body += "#EXT-X-STREAM-INF:BANDWIDTH=\(variant.bandwidth)"
            if let height = q.height {
                let width = height == 1440 ? 2560 : height == 1080 ? 1920 : height == 720 ? 1280 : height == 480 ? 852 : height == 360 ? 640 : 284
                body += ",RESOLUTION=\(width)x\(height)"
            }
            body += ",VIDEO=\"\(variant.folder)\"\n"
            body += "\(variant.mediaURL.absoluteString)\n"
        }
        try body.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private static func parseISO8601(_ raw: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: raw) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    private struct StreamMetaEnvelope: Decodable {
        struct DataBox: Decodable {
            let user: UserBox?
        }
        struct UserBox: Decodable {
            let login: String?
            let stream: StreamBox?
        }
        struct StreamBox: Decodable {
            let id: String?
            let createdAt: String?
        }
        let data: DataBox?
    }
}
