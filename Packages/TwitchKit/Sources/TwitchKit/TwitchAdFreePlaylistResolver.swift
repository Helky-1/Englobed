import Foundation

public struct TwitchResolvedMaster: Sendable {
    public let url: URL
    public let playlistBody: String

    public init(url: URL, playlistBody: String) {
        self.url = url
        self.playlistBody = playlistBody
    }
}

/// Résout un master HLS via proxies community (pas de fallback Usher).
public enum TwitchAdFreePlaylistResolver {
    private static let perProxyTimeout: TimeInterval = 3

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
        let login = channel.lowercased()
        let template = customTemplate
            ?? UserDefaults.standard.string(forKey: TwitchProxyConfig.customPlaylistProxyURLKey)
            ?? ""
        if let customURL = TwitchProxyConfig.expandCustomTemplate(template, channel: login) {
            if case .success(let url, let body) = await probe(customURL) {
                return try accepted(url, body: body)
            }
        }

        let urls = TwitchProxyConfig.builtinCandidateURLs(for: login)
        guard !urls.isEmpty else { throw TwitchError.proxyUnavailable }

        if let sticky = urls.first, case .success(let url, let body) = await probe(sticky) {
            return try accepted(url, body: body)
        }

        let remaining = Array(urls.dropFirst())
        let outcome = await withTaskGroup(of: ProbeOutcome.self, returning: ProbeOutcome.self) { group in
            for url in remaining {
                group.addTask { await probe(url) }
            }
            var notFound = 0
            var failed = 0
            var completed = 0
            for await outcome in group {
                completed += 1
                switch outcome {
                case .success(let url, let body):
                    group.cancelAll()
                    return .success(url, body)
                case .notFound:
                    notFound += 1
                case .failed:
                    failed += 1
                }
            }
            if notFound > 0, failed == 0, notFound == completed {
                return .notFound(remaining[0])
            }
            return .failed(remaining.first ?? urls[0], "all failed")
        }

        switch outcome {
        case .success(let url, let body):
            return try accepted(url, body: body)
        case .notFound:
            throw TwitchError.notFound
        case .failed:
            throw TwitchError.proxyUnavailable
        }
    }

    private static func accepted(_ url: URL, body: String) throws -> TwitchResolvedMaster {
        guard TwitchProxyConfig.isAllowedPlaylistMasterURL(url) else {
            throw TwitchError.proxyUnavailable
        }
        TwitchProxyConfig.rememberValidProxyHost(from: url)
        return TwitchResolvedMaster(url: url, playlistBody: body)
    }

    private enum ProbeOutcome: Sendable {
        case success(URL, String)
        case notFound(URL)
        case failed(URL, String)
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
            return .success(url, body)
        } catch {
            return .failed(url, error.localizedDescription)
        }
    }
}

public struct TwitchStreamResolver: Sendable {
    private let customTemplate: String?

    public init(customTemplate: String? = nil) {
        self.customTemplate = customTemplate
    }

    public func resolveHLSURL(channelLogin: String) async throws -> URL {
        try await resolvePlayback(channelLogin: channelLogin).masterURL
    }

    public func resolvePlayback(channelLogin: String) async throws -> TwitchPlaybackOffer {
        let login = channelLogin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !login.isEmpty else { throw TwitchError.notFound }
        let master = try await TwitchAdFreePlaylistResolver.resolveMaster(
            for: login,
            customTemplate: customTemplate
        )
        guard TwitchProxyConfig.isAllowedPlaylistMasterURL(master.url) else {
            throw TwitchError.proxyUnavailable
        }
        let qualities = TwitchHLSMasterParser.parse(body: master.playlistBody, masterURL: master.url)
        return TwitchPlaybackOffer(masterURL: master.url, qualities: qualities)
    }
}
