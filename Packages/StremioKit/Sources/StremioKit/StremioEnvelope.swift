import Foundation

/// API error from `api.strem.io` / `link.stremio.com` (annexe A.1).
public struct StremioAPIError: Error, Equatable, Sendable {
    public var message: String?
    public var code: Int?

    public init(message: String? = nil, code: Int? = nil) {
        self.message = message
        self.code = code
    }

    /// Code 1, or a message containing "password", means invalid credentials.
    public var isInvalidCredentials: Bool {
        if code == 1 { return true }
        return message?.localizedCaseInsensitiveContains("password") == true
    }

    /// Link-device poll: code not yet approved on the phone.
    public var isPendingLink: Bool { code == 101 }
}

extension StremioAPIError: LocalizedError {
    public var errorDescription: String? {
        message ?? "Erreur Stremio\(code.map { " (\($0))" } ?? "")"
    }
}

/// `{ "result": T }` or `{ "error": { "message"?, "code"? } }`. Decode `error` first when present and non-null.
public enum StremioEnvelope {
    private struct ErrorBody: Decodable {
        var message: String?
        var code: Int?
    }

    private struct Wrapper<T: Decodable>: Decodable {
        var result: T?
        var error: ErrorBody?
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let wrapper = try JSONDecoder().decode(Wrapper<T>.self, from: data)
        if let error = wrapper.error {
            throw StremioAPIError(message: error.message, code: error.code)
        }
        guard let result = wrapper.result else {
            throw StremioAPIError(message: "Réponse Stremio sans résultat")
        }
        return result
    }
}
