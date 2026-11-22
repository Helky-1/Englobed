import Foundation

/// Jeton d’accès playback live (GQL `streamPlaybackAccessToken`).
public struct TwitchPlaybackAccessToken: Sendable, Equatable {
    public let value: String
    public let signature: String

    public init(value: String, signature: String) {
        self.value = value
        self.signature = signature
    }
}

/// Client GQL minimal pour le token Usher (pas Helix).
public enum TwitchGQLPlayback {
    public static let endpoint = URL(string: "https://gql.twitch.tv/gql")!

    private static let streamQuery = """
        query StreamPlaybackAccessToken($login: String!, $platform: String!, $playerType: String!) {
          streamPlaybackAccessToken(channelName: $login, params: { platform: $platform, playerType: $playerType }) {
            signature
            value
          }
        }
        """

    public static func streamHeaders(oauthToken: String? = nil) -> [String: String] {
        var headers: [String: String] = [
            "Client-ID": TwitchConfig.gqlPlaybackClientID,
            "Device-ID": TwitchDeviceID.current(),
            "X-Device-Id": TwitchDeviceID.current(),
            "Content-Type": "application/json",
            "User-Agent": TwitchConfig.gqlUserAgent,
            "Origin": "https://player.twitch.tv",
            "Referer": "https://player.twitch.tv/",
        ]
        if let oauthToken, !oauthToken.isEmpty {
            headers["Authorization"] = "OAuth \(oauthToken)"
        }
        return headers
    }

    public static func fetchStreamAccessToken(
        login: String,
        platform: String = "web",
        playerType: String = "site",
        oauthToken: String? = nil
    ) async throws -> TwitchPlaybackAccessToken {
        let channel = login.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !channel.isEmpty else { throw TwitchError.notFound }

        let payload: [String: Any] = [
            "operationName": "StreamPlaybackAccessToken",
            "query": streamQuery,
            "variables": [
                "login": channel,
                "platform": platform,
                "playerType": playerType,
            ],
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        for (key, value) in streamHeaders(oauthToken: oauthToken) {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let (data, response) = try await TwitchHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TwitchError.httpStatus(-1) }
        switch http.statusCode {
        case 200...299: break
        case 401, 403: throw TwitchError.unauthorized
        case 404: throw TwitchError.notFound
        case 429:
            throw TwitchError.rateLimited(
                retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            )
        default:
            throw TwitchError.httpStatus(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(GQLEnvelope.self, from: data)
        if let message = decoded.errors?.first?.message, !message.isEmpty {
            let lowered = message.lowercased()
            if lowered.contains("not found") || lowered.contains("does not exist") {
                throw TwitchError.notFound
            }
            throw TwitchError.message(message)
        }
        guard let token = decoded.data?.streamPlaybackAccessToken,
              let value = token.value, !value.isEmpty,
              let signature = token.signature, !signature.isEmpty
        else {
            throw TwitchError.notFound
        }
        return TwitchPlaybackAccessToken(value: value, signature: signature)
    }

    private struct GQLEnvelope: Decodable {
        struct Errors: Decodable {
            let message: String?
        }
        struct DataBox: Decodable {
            let streamPlaybackAccessToken: TokenBox?
        }
        struct TokenBox: Decodable {
            let value: String?
            let signature: String?
        }
        let data: DataBox?
        let errors: [Errors]?
    }
}
