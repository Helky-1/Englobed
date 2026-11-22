import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct StremioHTTPClient: Sendable {
    public var linkBase: URL
    public var apiBase: URL
    public var session: URLSession

    public init(
        linkBase: URL = URL(string: "https://link.stremio.com")!,
        apiBase: URL = URL(string: "https://api.strem.io")!,
        session: URLSession = .shared
    ) {
        self.linkBase = linkBase
        self.apiBase = apiBase
        self.session = session
    }

    public func getEnvelope<T: Decodable>(_ type: T.Type, host: URL, path: String, query: [String: String] = [:]) async throws -> T {
        guard var components = URLComponents(url: host, resolvingAgainstBaseURL: false) else {
            throw StremioAPIError(message: "URL invalide")
        }
        let trimmed = path.hasPrefix("/") ? path : "/" + path
        components.percentEncodedPath = (components.percentEncodedPath.hasSuffix("/")
            ? String(components.percentEncodedPath.dropLast())
            : components.percentEncodedPath) + trimmed
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw StremioAPIError(message: "URL invalide") }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 30
        return try await send(type, request)
    }

    public func postEnvelope<T: Decodable>(_ type: T.Type, path: String, body: [String: Any]) async throws -> T {
        guard var components = URLComponents(url: apiBase, resolvingAgainstBaseURL: false) else {
            throw StremioAPIError(message: "URL invalide")
        }
        let trimmed = path.hasPrefix("/") ? path : "/" + path
        components.percentEncodedPath = (components.percentEncodedPath.hasSuffix("/")
            ? String(components.percentEncodedPath.dropLast())
            : components.percentEncodedPath) + trimmed
        guard let url = components.url else { throw StremioAPIError(message: "URL invalide") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(type, request)
    }

    private func send<T: Decodable>(_ type: T.Type, _ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw StremioAPIError(message: "Impossible de joindre Stremio")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // Some link endpoints still return JSON envelopes on non-2xx; try decode first.
            if let decoded = try? StremioEnvelope.decode(type, from: data) { return decoded }
            throw StremioAPIError(message: "Stremio a renvoyé une erreur (\(status))", code: status)
        }
        return try StremioEnvelope.decode(type, from: data)
    }
}

public struct LiveStremioAuthService: StremioAuthService {
    private let client: StremioHTTPClient

    public init(client: StremioHTTPClient = StremioHTTPClient()) {
        self.client = client
    }

    public func createLinkCode() async throws -> LinkCreateResult {
        let result: LinkCreateResult = try await client.getEnvelope(
            LinkCreateResult.self,
            host: client.linkBase,
            path: "api/v2/create",
            query: ["type": "Create"]
        )
        guard result.isValid else {
            throw StremioAPIError(message: "Code de liaison invalide")
        }
        return result
    }

    public func readLink(code: String) async throws -> String {
        let normalized = code.replacingOccurrences(of: " ", with: "").uppercased()
        let result: LinkAuthResult = try await client.getEnvelope(
            LinkAuthResult.self,
            host: client.linkBase,
            path: "api/v2/read",
            query: ["type": "Read", "code": normalized]
        )
        guard !result.authKey.isEmpty else {
            throw StremioAPIError(message: "Session Stremio vide")
        }
        return result.authKey
    }

    public func getUser(authKey: String) async throws -> StremioUser {
        try await client.postEnvelope(
            StremioUser.self,
            path: "api/getUser",
            body: ["type": "GetUser", "authKey": authKey]
        )
    }
}
