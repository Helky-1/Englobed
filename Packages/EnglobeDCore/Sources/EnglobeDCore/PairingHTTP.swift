import Foundation

/// Parsing / décisions HTTP purs pour le pairing local (sans Network / UI).
public enum PairingHTTP {
    public static let maxBodyBytes = 8_192
    public static let maxRequestBytes = 16_384
    public static let maxTransferBodyBytes = 1_024 * 1_024
    public static let maxTransferMultipartBodyBytes = maxTransferBodyBytes + maxRequestBytes
    public static let maxTransferRequestBytes = maxTransferMultipartBodyBytes + maxRequestBytes
    public static let maxConcurrentConnections = 4
    public static let idleTimeoutSeconds: TimeInterval = 10
    public static let pairingWindowSeconds: TimeInterval = 180

    public static let formURLEncodedType = "application/x-www-form-urlencoded"
    public static let multipartFormDataType = "multipart/form-data"

    public static let securityHeaders: [(String, String)] = [
        ("Cache-Control", "no-store"),
        ("Referrer-Policy", "no-referrer"),
        ("X-Content-Type-Options", "nosniff"),
        (
            "Content-Security-Policy",
            "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'"
        ),
    ]

    public struct RequestLine: Equatable, Sendable {
        public var method: String
        public var pathAndQuery: String
        public var path: String

        public init(method: String, pathAndQuery: String, path: String) {
            self.method = method
            self.pathAndQuery = pathAndQuery
            self.path = path
        }
    }

    public enum GETAuthResult: Equatable, Sendable {
        /// Afficher le formulaire avec le `k` de la requête (jamais le jeton serveur injecté).
        case allowForm(token: String)
        /// 403 — `countAsInvalidToken` si un `k` était présent mais invalide.
        case forbidden(countAsInvalidToken: Bool)
    }

    public static func parseRequestLine(from headers: String) -> RequestLine {
        let lines = headers.split(separator: "\r\n", omittingEmptySubsequences: false)
        let first = lines.first.map(String.init) ?? ""
        let parts = first.split(separator: " ")
        let method = parts.first.map(String.init) ?? "GET"
        let pathAndQuery = parts.dropFirst().first.map(String.init) ?? "/"
        let path = String(pathAndQuery.split(separator: "?").first ?? Substring(pathAndQuery))
        return RequestLine(method: method, pathAndQuery: pathAndQuery, path: path)
    }

    public static func queryValue(_ name: String, in pathAndQuery: String) -> String? {
        guard let qIndex = pathAndQuery.firstIndex(of: "?") else { return nil }
        let query = String(pathAndQuery[pathAndQuery.index(after: qIndex)...])
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2, kv[0] == name else { continue }
            return kv[1].removingPercentEncoding ?? kv[1]
        }
        return nil
    }

    public static func headerValue(_ name: String, from headers: String) -> String? {
        let needle = name.lowercased()
        for line in headers.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard parts.count == 2, parts[0].lowercased() == needle else { continue }
            return parts[1]
        }
        return nil
    }

    public static func contentLength(from headers: String) -> Int? {
        guard let raw = headerValue("Content-Length", from: headers) else { return nil }
        return Int(raw)
    }

    public static func contentType(from headers: String) -> String? {
        headerValue("Content-Type", from: headers)
    }

    /// Accepte `application/x-www-form-urlencoded` avec paramètres optionnels (`charset=…`).
    public static func isFormURLEncoded(contentType: String?) -> Bool {
        guard let contentType else { return false }
        let media = contentType.split(separator: ";", maxSplits: 1)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        return media == formURLEncodedType
    }

    public static func parseForm(_ body: String) -> [String: String] {
        var out: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2 else { continue }
            let key = kv[0].removingPercentEncoding ?? kv[0]
            let value = kv[1].replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? kv[1]
            out[key] = value
        }
        return out
    }

    public static func isMultipartFormData(contentType: String?) -> Bool {
        guard let contentType else { return false }
        let media = contentType.split(separator: ";", maxSplits: 1)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        return media == multipartFormDataType
    }

    public static func multipartBoundary(from contentType: String?) -> String? {
        guard isMultipartFormData(contentType: contentType), let contentType else { return nil }
        for parameter in contentType.split(separator: ";").dropFirst() {
            let parts = parameter.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2, parts[0].lowercased() == "boundary" else { continue }
            var value = parts[1]
            if value.count >= 2, value.first == "\"", value.last == "\"" {
                value = String(value.dropFirst().dropLast())
            }
            guard !value.isEmpty,
                  value.utf8.count <= 200,
                  !value.contains("\r"),
                  !value.contains("\n") else {
                return nil
            }
            return value
        }
        return nil
    }

    public static func parseMultipart(body: Data, contentType: String?) -> [String: Data]? {
        guard let boundary = multipartBoundary(from: contentType),
              let text = String(data: body, encoding: .utf8) else {
            return nil
        }
        let sections = text.components(separatedBy: "--\(boundary)")
        guard sections.count >= 3, sections[0].isEmpty else { return nil }
        var fields: [String: Data] = [:]
        var closed = false

        for section in sections.dropFirst() {
            if section.hasPrefix("--") {
                guard !closed else { return nil }
                let remainder = String(section.dropFirst(2))
                guard remainder.isEmpty || remainder == "\r\n" else { return nil }
                closed = true
                continue
            }
            guard !closed, section.hasPrefix("\r\n") else { return nil }
            let part = String(section.dropFirst(2))
            guard let headerEnd = part.range(of: "\r\n\r\n") else { return nil }
            let headers = String(part[..<headerEnd.lowerBound])
            let content = String(part[headerEnd.upperBound...])
            guard content.hasSuffix("\r\n") else { return nil }
            let value = String(content.dropLast(2))
            guard let name = multipartFieldName(from: headers),
                  !name.isEmpty,
                  fields[name] == nil else {
                return nil
            }
            fields[name] = Data(value.utf8)
        }
        guard closed,
              fields.count == 2,
              fields["k"] != nil,
              fields["file"] != nil else {
            return nil
        }
        return fields
    }

    private static func multipartFieldName(from headers: String) -> String? {
        for line in headers.components(separatedBy: "\r\n") {
            guard let colonRange = line.range(of: ":") else { continue }
            let key = String(line[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let value = String(line[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard key.lowercased() == "content-disposition" else { continue }
            let parameters = value.components(separatedBy: ";").map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parameters.first == "form-data" else { return nil }
            for parameter in parameters.dropFirst() {
                guard let eqRange = parameter.range(of: "=") else { continue }
                let pk = String(parameter[..<eqRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let pv = String(parameter[eqRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard pk.lowercased() == "name" else { continue }
                if pv.count >= 2, pv.first == "\"", pv.last == "\"" {
                    return String(pv.dropFirst().dropLast())
                }
                return pv
            }
        }
        return nil
    }

    /// GET : sans `k` valide → interdit ; ne jamais retomber sur le jeton de session serveur.
    public static func authorizeGET(queryToken: String?, sessionToken: String) -> GETAuthResult {
        guard let queryToken, !queryToken.isEmpty else {
            return .forbidden(countAsInvalidToken: false)
        }
        guard !sessionToken.isEmpty, ConstantTime.equal(queryToken, sessionToken) else {
            return .forbidden(countAsInvalidToken: true)
        }
        return .allowForm(token: queryToken)
    }

    public static func reasonPhrase(for status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 413: return "Payload Too Large"
        case 415: return "Unsupported Media Type"
        case 503: return "Service Unavailable"
        default: return "Error"
        }
    }
}
