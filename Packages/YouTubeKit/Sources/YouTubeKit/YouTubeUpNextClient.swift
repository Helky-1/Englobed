import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Une recommandation « up next » YouTube : la vidéo suivante proposée par
/// l'endpoint `next` de www.youtube.com pour la vidéo courante.
public struct YouTubeUpNextItem: Equatable, Sendable {
    public let videoID: YouTubeVideoID
    public let title: String
    public let channelName: String?
    public let durationSeconds: Int?
    public let thumbnailURL: String?

    public init(
        videoID: YouTubeVideoID,
        title: String,
        channelName: String? = nil,
        durationSeconds: Int? = nil,
        thumbnailURL: String? = nil
    ) {
        self.videoID = videoID
        self.title = title
        self.channelName = channelName
        self.durationSeconds = durationSeconds
        self.thumbnailURL = thumbnailURL
    }
}

/// Client de l'endpoint `next` de www.youtube.com (client WEB), pour le
/// « up next » du link player : les recommandations de la vidéo courante.
///
/// Même discipline que `YouTubeResolver` et `YouTubeMusicClient` : HTTP
/// injectable, visitor data memorisé (`X-Goog-Visitor-Id`), version client relue
/// sur la coquille HTML avec repli. Aucune credential OAuth.
public final class YouTubeUpNextClient: @unchecked Sendable {
    public static let origin = "https://www.youtube.com"
    public static let base = "https://www.youtube.com/youtubei/v1"
    public static let clientName = "WEB"
    public static let clientID = "1"
    /// Repli tant que la coquille HTML n'a pas été lue.
    public static let fallbackClientVersion = "2.20250721.00.00"
    public static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    private let http: any YouTubeHTTPPerforming
    private let clientVersion: String
    private let lock = NSLock()
    private var _visitorData: String?

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String = YouTubeUpNextClient.fallbackClientVersion
    ) {
        self.http = http
        self.clientVersion = clientVersion
    }

    private var visitorData: String? {
        lock.lock(); defer { lock.unlock() }
        return _visitorData
    }

    private func rememberVisitorData(_ value: String?) {
        guard let value, !value.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        _visitorData = value
    }

    /// Les recommandations de la vidéo, dans l'ordre de l'API (dédoublonnées).
    public func upNext(videoID: YouTubeVideoID) async throws -> [YouTubeUpNextItem] {
        let answer = try await post("next", body: ["videoId": videoID.rawValue])
        return YouTubeUpNextParser.items(from: answer)
    }

    public func upNext(videoID: YouTubeVideoID, limit: Int) async throws -> [YouTubeUpNextItem] {
        let answer = try await post("next", body: ["videoId": videoID.rawValue])
        return YouTubeUpNextParser.items(from: answer, excluding: videoID, limit: limit)
    }

    // MARK: - Transport

    private func post(_ endpoint: String, body: [String: Any]) async throws -> [String: Any] {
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

    private func postOnce(_ endpoint: String, body: [String: Any], visitorData: String?) async throws -> [String: Any] {
        var client: [String: Any] = [
            "clientName": Self.clientName,
            "clientVersion": clientVersion,
            "hl": "en",
            "gl": "US",
        ]
        if let visitorData { client["visitorData"] = visitorData }

        var payload = body
        payload["context"] = ["client": client]

        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            throw YouTubeError.invalidResponse
        }
        guard let url = URL(string: "\(Self.base)/\(endpoint)?prettyPrint=false") else {
            throw YouTubeError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.origin, forHTTPHeaderField: "Origin")
        request.setValue(Self.origin + "/", forHTTPHeaderField: "Referer")
        request.setValue(Self.clientID, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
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

    // MARK: - Version client vivante

    /// Relit `INNERTUBE_CLIENT_VERSION` sur la coquille HTML de youtube.com.
    /// Renvoie le repli si la lecture échoue.
    public static func fetchLiveClientVersion(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP()
    ) async -> String {
        guard let url = URL(string: origin + "/") else { return fallbackClientVersion }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await http.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  let html = String(data: data, encoding: .utf8) else {
                return fallbackClientVersion
            }
            let pattern = #""INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)""#
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                let version = String(html[range])
                if !version.isEmpty { return version }
            }
        } catch {
            // Repli silencieux : la version figée répond encore.
        }
        return fallbackClientVersion
    }
}
