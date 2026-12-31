import Foundation

public struct TwitchResolvedMaster: Sendable {
    public let url: URL
    public let playlistBody: String
    /// Plus haute hauteur vidéo détectée dans le master (ex. 1440).
    public let maxVideoHeight: Int?

    public init(url: URL, playlistBody: String, maxVideoHeight: Int? = nil) {
        self.url = url
        self.playlistBody = playlistBody
        self.maxVideoHeight = maxVideoHeight
            ?? TwitchHLSMasterParser.maxVideoHeight(body: playlistBody, masterURL: url)
    }

    public var has1440p: Bool { (maxVideoHeight ?? 0) >= 1440 }
}

/// Résout un master HLS via proxies community (pas de fallback Usher).
/// Race parallèle + choix du ladder le plus haut (1440p si un proxy le renvoie).
public enum TwitchAdFreePlaylistResolver {
    private static let perProxyTimeout: TimeInterval = 3
    /// Hauteur à partir de laquelle on arrête d’attendre d’autres proxies.
    private static let enhancedBroadcastingHeight = 1440

    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            if TwitchProxyConfig.isTwitchAdBearingPlaylistHost(request.url?.host) {
                return nil
            }
            return request
        }
    }

    private static let redirectGuard = RedirectGuard()

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = perProxyTimeout
        config.timeoutIntervalForResource = perProxyTimeout
        config.waitsForConnectivity = false
        config.httpShouldSetCookies = false
        return URLSession(configuration: config, delegate: redirectGuard, delegateQueue: nil)
    }()

    public static let streamHeaders: [String: String] = [
        "Referer": "https://player.twitch.tv",
        "Origin": "https://player.twitch.tv",
        "User-Agent": TwitchConfig.gqlUserAgent,
    ]

    public static func resolveMasterURL(
        for channel: String,
        customTemplate: String? = nil
    ) async throws -> URL {
        try await resolveMaster(for: channel, customTemplate: customTemplate).url
    }

    public static func resolveMaster(
        for channel: String,
        customTemplate: String? = nil
    ) async throws -> TwitchResolvedMaster {
        let login = channel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !login.isEmpty else { throw TwitchError.notFound }

        let template = customTemplate
            ?? UserDefaults.standard.string(forKey: TwitchProxyConfig.customPlaylistProxyURLKey)
            ?? ""
        if let customURL = TwitchProxyConfig.expandCustomTemplate(template, channel: login) {
            switch await probe(customURL) {
            case .success(let candidate):
                return try accepted(candidate)
            case .notFound:
                break
            case .passthrough:
                TwitchProxyConfig.markFailedProxyHost(customURL.host)
            case .failed:
                TwitchProxyConfig.markFailedProxyHost(customURL.host)
            }
        }

        let urls = TwitchProxyConfig.builtinCandidateURLs(for: login)
        guard !urls.isEmpty else { throw TwitchError.proxyUnavailable }

        let preferredHost = urls.first?.host?.lowercased()
        let outcome = await raceBest(urls: urls, preferredHost: preferredHost)

        switch outcome {
        case .success(let candidate):
            return try accepted(candidate)
        case .notFound:
            throw TwitchError.notFound
        case .passthrough:
            throw TwitchError.proxyPassthrough
        case .failed:
            throw TwitchError.proxyUnavailable
        }
    }

    /// Parmi un proxy parmi plusieurs : meilleur `maxVideoHeight`, sticky host en tie-break.
    static func pickBestCandidate(
        _ candidates: [ProxyPlaylistCandidate],
        preferredHost: String?
    ) -> ProxyPlaylistCandidate? {
        guard !candidates.isEmpty else { return nil }
        let preferred = preferredHost?.lowercased()
        return candidates.max { a, b in
            if a.maxVideoHeight != b.maxVideoHeight {
                return a.maxVideoHeight < b.maxVideoHeight
            }
            let aPreferred = preferred.map { a.url.host?.lowercased() == $0 } ?? false
            let bPreferred = preferred.map { b.url.host?.lowercased() == $0 } ?? false
            if aPreferred != bPreferred { return !aPreferred && bPreferred }
            return false
        }
    }

    private static func accepted(_ candidate: ProxyPlaylistCandidate) throws -> TwitchResolvedMaster {
        guard TwitchProxyConfig.isAllowedPlaylistMasterURL(candidate.url) else {
            throw TwitchError.proxyUnavailable
        }
        TwitchProxyConfig.rememberValidProxyHost(from: candidate.url)
        return TwitchResolvedMaster(
            url: candidate.url,
            playlistBody: candidate.body,
            maxVideoHeight: candidate.maxVideoHeight
        )
    }

    private enum ProbeOutcome: Sendable {
        case success(ProxyPlaylistCandidate)
        case notFound(URL)
        case passthrough(URL)
        case failed(URL, String)
    }

    private static func raceBest(urls: [URL], preferredHost: String?) async -> ProbeOutcome {
        await withTaskGroup(of: ProbeOutcome.self, returning: ProbeOutcome.self) { group in
            for url in urls {
                group.addTask { await probe(url) }
            }

            var successes: [ProxyPlaylistCandidate] = []
            var notFound = 0
            var passthrough = 0
            var failed = 0
            var completed = 0

            for await outcome in group {
                completed += 1
                switch outcome {
                case .success(let candidate):
                    successes.append(candidate)
                    if candidate.maxVideoHeight >= enhancedBroadcastingHeight {
                        group.cancelAll()
                        if let best = pickBestCandidate(successes, preferredHost: preferredHost) {
                            return .success(best)
                        }
                    }
                case .notFound:
                    // 404 = chaîne offline / absente : ne pas blacklister le proxy.
                    notFound += 1
                case .passthrough(let url):
                    passthrough += 1
                    // Passthrough CDN Twitch = pubs possibles : cooldown comme un échec proxy.
                    TwitchProxyConfig.markFailedProxyHost(url.host)
                case .failed(let url, _):
                    failed += 1
                    TwitchProxyConfig.markFailedProxyHost(url.host)
                }
            }

            if let best = pickBestCandidate(successes, preferredHost: preferredHost) {
                return .success(best)
            }
            if notFound > 0, failed == 0, passthrough == 0, notFound == completed {
                return .notFound(urls[0])
            }
            if passthrough > 0, successes.isEmpty {
                return .passthrough(urls[0])
            }
            return .failed(urls[0], "all failed")
        }
    }

    private static func probe(_ url: URL) async -> ProbeOutcome {
        guard TwitchProxyConfig.isAllowedPlaylistMasterURL(url) else {
            return .failed(url, "first-party host")
        }
        do {
            var request = URLRequest(url: url)
            for (key, value) in streamHeaders {
                request.setValue(value, forHTTPHeaderField: key)
            }
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed(url, "bad response")
            }
            if http.statusCode == 404 { return .notFound(url) }
            guard (200...299).contains(http.statusCode),
                  let body = String(data: data, encoding: .utf8),
                  body.contains("#EXTM3U")
            else {
                return .failed(url, "status \(http.statusCode)")
            }
            // Proxies community qui se contentent de renvoyer Usher/ttvnw : pas « ad-free ».
            if TwitchProxyConfig.masterPassesThroughTwitchCDN(body: body, masterURL: url) {
                return .passthrough(url)
            }
            let height = TwitchHLSMasterParser.maxVideoHeight(body: body, masterURL: url) ?? 0
            return .success(ProxyPlaylistCandidate(url: url, body: body, maxVideoHeight: height))
        } catch {
            return .failed(url, error.localizedDescription)
        }
    }
}

public struct ProxyPlaylistCandidate: Sendable, Equatable {
    public let url: URL
    public let body: String
    public let maxVideoHeight: Int

    public init(url: URL, body: String, maxVideoHeight: Int) {
        self.url = url
        self.body = body
        self.maxVideoHeight = maxVideoHeight
    }
}

public struct TwitchStreamResolver: Sendable {
    private let customTemplate: String?
    private let masterResolver: @Sendable (String, String?) async throws -> TwitchResolvedMaster

    public init(customTemplate: String? = nil) {
        self.customTemplate = customTemplate
        self.masterResolver = { channel, template in
            try await TwitchAdFreePlaylistResolver.resolveMaster(
                for: channel,
                customTemplate: template
            )
        }
    }

    init(
        customTemplate: String? = nil,
        masterResolver: @escaping @Sendable (String, String?) async throws -> TwitchResolvedMaster
    ) {
        self.customTemplate = customTemplate
        self.masterResolver = masterResolver
    }

    public func resolveHLSURL(
        channelLogin: String,
        oauthToken: String? = nil,
        adProtection: TwitchAdProtectionMode = .delay
    ) async throws -> URL {
        try await resolvePlayback(
            channelLogin: channelLogin,
            oauthToken: oauthToken,
            adProtection: adProtection
        ).masterURL
    }

    /// Résolution via proxy community ou personnalisé, sans fallback direct.
    public func resolvePlayback(
        channelLogin: String,
        oauthToken: String? = nil,
        adProtection: TwitchAdProtectionMode = .delay
    ) async throws -> TwitchPlaybackOffer {
        _ = oauthToken
        _ = adProtection
        let login = channelLogin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !login.isEmpty else { throw TwitchError.notFound }

        let master = try await masterResolver(login, customTemplate)
        guard TwitchProxyConfig.isAllowedPlaylistMasterURL(master.url) else {
            throw TwitchError.proxyUnavailable
        }
        let qualities = TwitchHLSMasterParser.parse(body: master.playlistBody, masterURL: master.url)
        return TwitchPlaybackOffer(
            masterURL: master.url,
            qualities: qualities,
            maxVideoHeight: master.maxVideoHeight,
            delivery: .communityProxy,
            httpHeaders: TwitchAdFreePlaylistResolver.streamHeaders
        )
    }
}
