import Foundation

/// Résolution master HLS via Usher officiel (peut contenir des pubs stitchées).
public enum TwitchUsherPlaylist {
    public static let platform = "web"
    public static let playerType = "site"

    /// Headers HTTP pour lire Usher / CDN Twitch dans AVPlayer.
    public static func streamHeaders(oauthToken: String? = nil) -> [String: String] {
        var headers = TwitchGQLPlayback.streamHeaders(oauthToken: oauthToken)
        headers.removeValue(forKey: "Content-Type")
        return headers
    }

    public static func masterURL(
        login: String,
        token: TwitchPlaybackAccessToken,
        platform: String = platform,
        supportedCodecs: String = TwitchProxyConfig.supportedCodecsQueryValue
    ) -> URL? {
        let channel = login.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !channel.isEmpty else { return nil }
        var comps = URLComponents(string: "https://usher.ttvnw.net/api/v2/channel/hls/\(channel).m3u8")
        comps?.queryItems = [
            URLQueryItem(name: "allow_source", value: "true"),
            URLQueryItem(name: "allow_audio_only", value: "true"),
            URLQueryItem(name: "fast_bread", value: "true"),
            URLQueryItem(name: "include_unavailable", value: "true"),
            URLQueryItem(name: "multigroup_video", value: "false"),
            URLQueryItem(name: "p", value: String(Int.random(in: 0...9_999_999))),
            URLQueryItem(name: "platform", value: platform),
            URLQueryItem(name: "playlist_include_framerate", value: "true"),
            URLQueryItem(name: "supported_codecs", value: supportedCodecs),
            URLQueryItem(name: "sig", value: token.signature),
            URLQueryItem(name: "token", value: token.value),
        ]
        return comps?.url
    }

    public static func resolvePlayback(
        channelLogin: String,
        oauthToken: String? = nil
    ) async throws -> TwitchPlaybackOffer {
        let login = channelLogin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !login.isEmpty else { throw TwitchError.notFound }

        let access = try await TwitchGQLPlayback.fetchStreamAccessToken(
            login: login,
            platform: platform,
            playerType: playerType,
            oauthToken: oauthToken
        )
        guard let url = masterURL(login: login, token: access) else {
            throw TwitchError.proxyUnavailable
        }

        let headers = streamHeaders(oauthToken: oauthToken)
        var request = URLRequest(url: url)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, response) = try await TwitchHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TwitchError.httpStatus(-1) }
        if http.statusCode == 404 { throw TwitchError.notFound }
        guard (200...299).contains(http.statusCode),
              let body = String(data: data, encoding: .utf8),
              body.contains("#EXTM3U")
        else {
            throw TwitchError.httpStatus(http.statusCode)
        }

        let qualities = TwitchHLSMasterParser.parse(body: body, masterURL: url)
        let height = TwitchHLSMasterParser.maxVideoHeight(body: body, masterURL: url)
        return TwitchPlaybackOffer(
            masterURL: url,
            qualities: qualities,
            maxVideoHeight: height,
            delivery: .usher,
            httpHeaders: headers
        )
    }
}
