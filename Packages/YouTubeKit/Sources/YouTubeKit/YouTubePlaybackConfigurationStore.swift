import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public actor YouTubePlaybackConfigurationStore {
    nonisolated public static let defaultRemoteURL = URL(
        string: "https://raw.githubusercontent.com/Helky-1/Englobed/main/Configuration/youtube-playback-clients.json"
    )

    nonisolated public static var defaultCacheURL: URL {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return directory.appendingPathComponent("YouTubePlaybackConfiguration.json")
    }

    private let http: any YouTubeHTTPPerforming
    private let remoteURL: URL?
    private let cacheURL: URL?
    private let refreshInterval: TimeInterval
    private var current: YouTubePlaybackConfiguration
    private var source: YouTubeConfigurationSource = .bundled
    private var lastFetchedAt: Date?
    private var lastAttemptAt: Date?
    private var lastError: YouTubeConfigurationError?

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        remoteURL: URL? = YouTubePlaybackConfigurationStore.defaultRemoteURL,
        cacheURL: URL? = YouTubePlaybackConfigurationStore.defaultCacheURL,
        fallback: YouTubePlaybackConfiguration = .bundled,
        refreshInterval: TimeInterval = 6 * 3600
    ) {
        self.http = http
        self.remoteURL = remoteURL
        self.cacheURL = cacheURL
        self.refreshInterval = max(0, refreshInterval)
        self.current = fallback
        if let cacheURL,
           let data = try? Data(contentsOf: cacheURL),
           let cache = try? JSONDecoder().decode(YouTubePlaybackConfigurationCache.self, from: data),
           cache.configuration.isValid {
            current = cache.configuration
            source = .cache
            lastFetchedAt = cache.savedAt
        }
    }

    public func snapshot() -> YouTubeConfigurationSnapshot {
        YouTubeConfigurationSnapshot(
            configuration: current,
            source: source,
            lastFetchedAt: lastFetchedAt,
            lastError: lastError
        )
    }

    public func refreshIfNeeded() async -> YouTubeConfigurationSnapshot {
        let elapsed = lastAttemptAt.map { Date.now.timeIntervalSince($0) } ?? .infinity
        let interval = lastError == nil ? refreshInterval : min(refreshInterval, 60)
        if elapsed >= interval {
            return await refresh()
        }
        return snapshot()
    }

    public func refresh() async -> YouTubeConfigurationSnapshot {
        lastAttemptAt = .now
        guard let remoteURL, remoteURL.scheme?.lowercased() == "https", remoteURL.host != nil else {
            lastError = .invalidURL
            return snapshot()
        }
        do {
            var request = URLRequest(url: remoteURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 10
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw YouTubeConfigurationError.invalidResponse
            }
            guard (200..<300).contains(httpResponse.statusCode) else {
                if httpResponse.statusCode == 404 {
                    lastError = nil
                    return snapshot()
                }
                throw YouTubeConfigurationError.httpStatus(httpResponse.statusCode)
            }
            guard data.count <= 64 * 1024 else {
                throw YouTubeConfigurationError.invalidResponse
            }
            let configuration: YouTubePlaybackConfiguration
            do {
                configuration = try JSONDecoder().decode(YouTubePlaybackConfiguration.self, from: data)
            } catch {
                throw YouTubeConfigurationError.invalidConfiguration
            }
            guard configuration.isValid, configuration.version >= current.version else {
                throw YouTubeConfigurationError.invalidConfiguration
            }
            let fetchedAt = Date.now
            writeCache(configuration: configuration, savedAt: fetchedAt)
            current = configuration
            source = .remote
            lastFetchedAt = fetchedAt
            lastError = nil
        } catch let error as YouTubeConfigurationError {
            lastError = error
        } catch {
            lastError = .transport
        }
        return snapshot()
    }

    private func writeCache(configuration: YouTubePlaybackConfiguration, savedAt: Date) {
        guard let cacheURL,
              let data = try? JSONEncoder().encode(
                YouTubePlaybackConfigurationCache(savedAt: savedAt, configuration: configuration)
              ) else { return }
        let directory = cacheURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: cacheURL, options: .atomic)
    }
}
