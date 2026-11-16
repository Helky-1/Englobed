import Foundation

/// OAuth Device Authorization Flow (code TV + polling).
public struct TwitchAuthService: Sendable {
    private let config: TwitchConfig

    public init(config: TwitchConfig = .default) {
        self.config = config
    }

    public func beginDeviceCode(scopes: String = TwitchConfig.defaultScopes) async throws -> TwitchDeviceCode {
        guard config.isConfigured else { throw TwitchError.notConfigured }
        let url = config.idBaseURL.appendingPathComponent("oauth2/device")
        let (code, _) = try await TwitchHTTP.postFormJSON(
            TwitchDeviceCode.self,
            url: url,
            parameters: [
                "client_id": config.clientID,
                "scopes": scopes,
            ]
        )
        return code
    }

    public func awaitToken(for code: TwitchDeviceCode) async throws -> TwitchTokens {
        let deadline = Date().addingTimeInterval(code.expiresIn)
        let pollInterval = max(code.interval, 1)
        let url = config.idBaseURL.appendingPathComponent("oauth2/token")

        while Date() < deadline {
            try Task.checkCancellation()
            var parameters: [String: String] = [
                "client_id": config.clientID,
                "device_code": code.deviceCode,
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                "scopes": TwitchConfig.defaultScopes,
            ]
            if let secret = config.clientSecret, !secret.isEmpty {
                parameters["client_secret"] = secret
            }
            do {
                let (data, http) = try await TwitchHTTP.postFormRaw(url: url, parameters: parameters)
                if (200...299).contains(http.statusCode) {
                    let response = try JSONDecoder().decode(TwitchTokenResponse.self, from: data)
                    return response.tokens()
                }
                let message = (try? JSONDecoder().decode(TwitchOAuthErrorBody.self, from: data))?.message?
                    .lowercased() ?? ""
                if message.contains("authorization_pending") || message.contains("slow_down") {
                    try await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
                    continue
                }
                if message.contains("expired") || message.contains("access_denied") {
                    throw TwitchError.expired
                }
                if http.statusCode == 401 || http.statusCode == 403 {
                    throw TwitchError.unauthorized
                }
            } catch is CancellationError {
                throw TwitchError.cancelled
            } catch let error as TwitchError {
                throw error
            } catch {
                try await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
            }
        }
        throw TwitchError.expired
    }

    public func refresh(_ refreshToken: String) async throws -> TwitchTokens {
        guard config.isConfigured else { throw TwitchError.notConfigured }
        var parameters: [String: String] = [
            "client_id": config.clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
        ]
        if let secret = config.clientSecret, !secret.isEmpty {
            parameters["client_secret"] = secret
        }
        let url = config.idBaseURL.appendingPathComponent("oauth2/token")
        let (response, _) = try await TwitchHTTP.postFormJSON(
            TwitchTokenResponse.self,
            url: url,
            parameters: parameters
        )
        return response.tokens(previousRefreshToken: refreshToken)
    }
}
