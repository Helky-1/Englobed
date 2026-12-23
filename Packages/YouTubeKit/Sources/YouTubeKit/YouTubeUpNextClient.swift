import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class YouTubeUpNextClient: @unchecked Sendable {
    public static let origin = "https://www.youtube.com"
    public static let base = "https://www.youtube.com/youtubei/v1"
    public static let clientName = "WEB"
    public static let clientID = "1"
    public static let fallbackClientVersion = "2.20250721.00.00"
    public static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    private let http: any YouTubeHTTPPerforming
    private let authorizationProvider: (any YouTubeInnerTubeAuthorizationProviding)?
    private let localeProvider: YouTubeInnerTubeLocaleProvider
    private let lock = NSLock()
    private var _clientVersion: String
    private var _apiKey: String?
    private var _visitorData: String?
    private var _hasLiveConfiguration = false

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String = YouTubeUpNextClient.fallbackClientVersion,
        apiKey: String? = nil,
        authorizationProvider: (any YouTubeInnerTubeAuthorizationProviding)? = nil,
        localeProvider: @escaping YouTubeInnerTubeLocaleProvider = { .localFallback }
    ) {
        self.http = http
        self._clientVersion = clientVersion
        self._apiKey = apiKey
        self.authorizationProvider = authorizationProvider
        self.localeProvider = localeProvider
    }

    private var configuration: (version: String, apiKey: String?) {
        lock.lock()
        defer { lock.unlock() }
        return (_clientVersion, _apiKey)
    }

    private var visitorData: String? {
        lock.lock()
        defer { lock.unlock() }
        return _visitorData
    }

    private func rememberVisitorData(_ value: String?) {
        guard let value, !value.isEmpty else { return }
        lock.lock()
        _visitorData = value
        lock.unlock()
    }

    private var needsLiveConfigurationRefresh: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !_hasLiveConfiguration
    }

    private func storeLiveConfiguration(_ configuration: YouTubeInnerTubeConfiguration) {
        lock.lock()
        _clientVersion = configuration.clientVersion
        _apiKey = configuration.apiKey
        _hasLiveConfiguration = true
        lock.unlock()
    }

    func refreshLiveConfigurationIfNeeded(force: Bool = false) async {
        guard force || needsLiveConfigurationRefresh else { return }
        let configuration = await Self.fetchLiveConfiguration(http: http)
        storeLiveConfiguration(configuration)
    }

    public func upNext(videoID: YouTubeVideoID) async throws -> [YouTubeUpNextItem] {
        let answer = try await post("next", body: ["videoId": videoID.rawValue])
        return YouTubeUpNextParser.items(from: answer)
    }

    public func upNext(videoID: YouTubeVideoID, limit: Int) async throws -> [YouTubeUpNextItem] {
        let answer = try await post("next", body: ["videoId": videoID.rawValue])
        return YouTubeUpNextParser.items(from: answer, excluding: videoID, limit: limit)
    }

    func post(_ endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        var sentVisitor = visitorData
        for attempt in 0..<2 {
            try Task.checkCancellation()
            let answer = try await postOnce(endpoint, body: body, visitorData: sentVisitor)
            guard let next = (answer["responseContext"] as? [String: Any])?["visitorData"] as? String,
                  !next.isEmpty else {
                return answer
            }
            let isNew = sentVisitor != next
            rememberVisitorData(next)
            if attempt == 0 && isNew {
                sentVisitor = next
                continue
            }
            return answer
        }
        throw YouTubeError.invalidResponse
    }

    private func postOnce(
        _ endpoint: String,
        body: [String: Any],
        visitorData: String?
    ) async throws -> [String: Any] {
        let authorization: YouTubeInnerTubeAuthorization?
        if let authorizationProvider {
            authorization = try await authorizationProvider.innerTubeAuthorization()
        } else {
            authorization = nil
        }
        let currentConfiguration = configuration
        let clientName = authorization?.clientName ?? Self.clientName
        let clientID = authorization?.clientID ?? Self.clientID
        let clientVersion = authorization?.clientVersion ?? currentConfiguration.version
        let origin = authorization?.origin ?? Self.origin
        let base = authorization?.baseURL.absoluteString ?? Self.base
        let locale = localeProvider()
        var client: [String: Any] = [
            "clientName": clientName,
            "clientVersion": clientVersion,
            "hl": locale.hl,
            "gl": locale.gl,
        ]
        if let visitorData {
            client["visitorData"] = visitorData
        }
        var payload = body
        payload["context"] = ["client": client]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload),
              var components = URLComponents(string: "\(base)/\(endpoint)") else {
            throw YouTubeError.invalidResponse
        }
        var queryItems = [URLQueryItem(name: "prettyPrint", value: "false")]
        if authorization == nil, let apiKey = currentConfiguration.apiKey {
            queryItems.append(URLQueryItem(name: "key", value: apiKey))
        }
        components.queryItems = queryItems
        guard let url = components.url else {
            throw YouTubeError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(authorization?.userAgent ?? Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(origin, forHTTPHeaderField: "Origin")
        request.setValue(origin + "/", forHTTPHeaderField: "Referer")
        request.setValue(clientID, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let authorization {
            request.setValue("Bearer \(authorization.accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch is CancellationError {
            throw YouTubeError.cancelled
        } catch let error as YouTubeError where error == .cancelled {
            throw error
        } catch {
            throw YouTubeError.transport
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw YouTubeError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw YouTubeError.httpStatus(httpResponse.statusCode)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let answer = object as? [String: Any] else {
            throw YouTubeError.invalidResponse
        }
        return answer
    }

    public static func fetchLiveConfiguration(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP()
    ) async -> YouTubeInnerTubeConfiguration {
        guard let url = URL(string: origin + "/") else {
            return YouTubeInnerTubeConfiguration(clientVersion: fallbackClientVersion, apiKey: nil)
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await http.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  let html = String(data: data, encoding: .utf8) else {
                return YouTubeInnerTubeConfiguration(clientVersion: fallbackClientVersion, apiKey: nil)
            }
            let version = firstMatch(#""INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)""#, in: html)
            let apiKey = firstMatch(#""INNERTUBE_API_KEY"\s*:\s*"([^"]+)""#, in: html)
            return YouTubeInnerTubeConfiguration(
                clientVersion: version ?? fallbackClientVersion,
                apiKey: apiKey
            )
        } catch {
            return YouTubeInnerTubeConfiguration(clientVersion: fallbackClientVersion, apiKey: nil)
        }
    }

    public static func fetchLiveClientVersion(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP()
    ) async -> String {
        let configuration = await fetchLiveConfiguration(http: http)
        return configuration.clientVersion
    }

    private static func firstMatch(_ pattern: String, in html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: html,
                  range: NSRange(html.startIndex..., in: html)
              ),
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        let value = String(html[range])
        return value.isEmpty ? nil : value
    }
}
