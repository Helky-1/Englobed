import Foundation

enum TwitchHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = true
        return URLSession(configuration: config)
    }()

    static func formBody(_ parameters: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = parameters
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return (components.percentEncodedQuery ?? "").data(using: .utf8) ?? Data()
    }

    static func getJSON<T: Decodable>(
        _ type: T.Type,
        url: URL,
        headers: [String: String]
    ) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await session.data(for: request)
        try throwIfNeeded(response: response, data: data)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw TwitchError.decoding
        }
    }

    static func postFormJSON<T: Decodable>(
        _ type: T.Type,
        url: URL,
        parameters: [String: String],
        headers: [String: String] = [:]
    ) async throws -> (T, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        request.httpBody = formBody(parameters)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TwitchError.httpStatus(-1) }
        if (200...299).contains(http.statusCode) {
            do {
                return (try JSONDecoder().decode(T.self, from: data), http)
            } catch {
                throw TwitchError.decoding
            }
        }
        let message = (try? JSONDecoder().decode(TwitchOAuthErrorBody.self, from: data))?.message?
            .lowercased() ?? ""
        throw mapOAuthError(status: http.statusCode, message: message, response: http)
    }

    static func postFormRaw(
        url: URL,
        parameters: [String: String]
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(parameters)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TwitchError.httpStatus(-1) }
        return (data, http)
    }

    private static func throwIfNeeded(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw TwitchError.httpStatus(-1) }
        switch http.statusCode {
        case 200...299: return
        case 401, 403: throw TwitchError.unauthorized
        case 404: throw TwitchError.notFound
        case 429:
            throw TwitchError.rateLimited(
                retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            )
        default:
            throw TwitchError.httpStatus(http.statusCode)
        }
    }

    private static func mapOAuthError(status: Int, message: String, response: HTTPURLResponse) -> TwitchError {
        switch status {
        case 400 where message.contains("authorization_pending") || message.contains("slow_down"):
            return .message("authorization_pending")
        case 400 where message.contains("expired") || message.contains("access_denied"):
            return .expired
        case 401, 403:
            return .unauthorized
        case 429:
            return .rateLimited(
                retryAfter: response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            )
        default:
            return .httpStatus(status)
        }
    }
}
