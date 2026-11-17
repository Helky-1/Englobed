import Darwin
import Foundation
import Network
import Security

/// Mini serveur HTTP local pour saisir un secret (jeton TMDB, credentials IPTV) depuis le téléphone via QR.
///
/// Contrat pairing :
/// 1. `start` ouvre un port TCP éphémère (OS) + jeton session à usage unique (`k`, 6 caractères).
/// 2. Le QR encode `http://host:port/?k=<jeton>` — le formulaire GET injecte `k` en champ caché.
/// 3. `POST /save` refuse tout payload sans `k` valide ; le jeton n’est consommé qu’après succès.
/// 4. Fenêtre max `pairingWindow` (3 min), puis `stop` automatique.
/// 5. Corps borné : `Content-Length` respecté, plafond 8 KiB (requête totale ≤ 16 KiB).
@MainActor
final class LocalPairingServer: ObservableObject {
    enum Kind: String {
        case tmdb
        case iptv
    }

    static let pairingWindow: TimeInterval = 180
    private static let maxBodyBytes = 8_192
    private static let maxRequestBytes = 16_384

    @Published private(set) var isRunning = false
    @Published private(set) var pairURL: URL?
    @Published private(set) var lastError: String?

    private var listener: NWListener?
    private var timeoutTask: Task<Void, Never>?
    private var boundPort: NWEndpoint.Port?
    private var onToken: ((String) -> Void)?
    /// État partagé avec les callbacks Network (hors MainActor).
    private nonisolated let session = PairingSession()

    func start(kind: Kind, onToken: @escaping (String) -> Void) {
        stop()
        session.reset(kind: kind, token: Self.makeSessionToken())
        self.onToken = onToken
        lastError = nil
        do {
            let params = NWParameters.tcp
            // Port éphémère assigné par l’OS (non prévisible), embarqué dans le QR.
            let listener = try NWListener(using: params, on: .any)
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    switch state {
                    case .ready:
                        self?.boundPort = listener.port
                        self?.isRunning = true
                        self?.pairURL = self?.makePairURL()
                    case .failed(let error):
                        self?.lastError = error.localizedDescription
                        self?.isRunning = false
                    default:
                        break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }
            listener.start(queue: .global(qos: .userInitiated))
            self.listener = listener
            boundPort = listener.port
            pairURL = makePairURL()
            isRunning = true
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.pairingWindow))
                guard !Task.isCancelled else { return }
                await MainActor.run { self?.stop() }
            }
        } catch {
            lastError = error.localizedDescription
            isRunning = false
            session.clear()
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        listener?.cancel()
        listener = nil
        boundPort = nil
        isRunning = false
        pairURL = nil
        onToken = nil
        session.clear()
    }

    private func makePairURL() -> URL? {
        let host = firstLANAddress() ?? "apple-tv.local"
        let port = boundPort?.rawValue ?? listener?.port?.rawValue
        guard let port, port > 0 else { return nil }
        let token = session.tokenSnapshot()
        guard !token.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = Int(port)
        components.path = "/"
        components.queryItems = [URLQueryItem(name: "k", value: token)]
        return components.url
    }

    private func firstLANAddress() -> String? {
        var addresses: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let interface = ptr {
            defer { ptr = interface.pointee.ifa_next }
            let flags = Int32(interface.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            guard let addr = interface.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if result == 0 {
                let ip = String(cString: hostname)
                if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || ip.hasPrefix("172.") {
                    addresses.append(ip)
                }
            }
        }
        return addresses.first
    }

    private nonisolated static func makeSessionToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 6)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            return String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8))
        }
        let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    private nonisolated func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        receiveRequest(connection: connection, buffer: Data())
    }

    private nonisolated func receiveRequest(connection: NWConnection, buffer: Data) {
        if buffer.count > Self.maxRequestBytes {
            connection.send(content: Self.http(413, html: Self.errorPage("Requête trop grande")), completion: .contentProcessed { _ in
                connection.cancel()
            })
            return
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }
            var next = buffer
            if let data, !data.isEmpty {
                next.append(data)
            }
            if next.count > Self.maxRequestBytes {
                connection.send(content: Self.http(413, html: Self.errorPage("Requête trop grande")), completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            guard let headerEnd = Self.headerTerminatorRange(in: next) else {
                if isComplete {
                    connection.cancel()
                    return
                }
                self.receiveRequest(connection: connection, buffer: next)
                return
            }
            let headerData = next.subdata(in: 0..<headerEnd.lowerBound)
            guard let headerText = String(data: headerData, encoding: .utf8) else {
                connection.cancel()
                return
            }
            let contentLength = Self.contentLength(from: headerText) ?? 0
            if contentLength < 0 || contentLength > Self.maxBodyBytes {
                connection.send(content: Self.http(413, html: Self.errorPage("Corps trop grand")), completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            let bodyStart = headerEnd.upperBound
            let have = next.count - bodyStart
            if have < contentLength {
                if isComplete {
                    connection.cancel()
                    return
                }
                self.receiveRequest(connection: connection, buffer: next)
                return
            }
            let bodyData = contentLength > 0
                ? next.subdata(in: bodyStart..<(bodyStart + contentLength))
                : Data()
            let bodyText = String(data: bodyData, encoding: .utf8) ?? ""
            let response = self.respond(headers: headerText, body: bodyText)
            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private nonisolated static func headerTerminatorRange(in data: Data) -> Range<Int>? {
        let needle = Data("\r\n\r\n".utf8)
        return data.range(of: needle)
    }

    private nonisolated static func contentLength(from headers: String) -> Int? {
        for line in headers.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard parts.count == 2, parts[0].lowercased() == "content-length" else { continue }
            return Int(parts[1])
        }
        return nil
    }

    private nonisolated func respond(headers: String, body: String) -> Data {
        let lines = headers.split(separator: "\r\n", omittingEmptySubsequences: false)
        let first = lines.first.map(String.init) ?? ""
        let parts = first.split(separator: " ")
        let method = parts.first.map(String.init) ?? "GET"
        let pathAndQuery = parts.dropFirst().first.map(String.init) ?? "/"
        let path = String(pathAndQuery.split(separator: "?").first ?? Substring(pathAndQuery))
        let queryToken = Self.queryValue("k", in: pathAndQuery)
        let kind = session.kindSnapshot()

        if method == "POST", path.hasPrefix("/save") {
            let form = Self.parseForm(body)
            let submitted = (form["k"] ?? queryToken ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard session.matches(submitted) else {
                return Self.http(403, html: Self.errorPage("Session de pairing invalide ou expirée"))
            }
            switch kind {
            case .tmdb:
                let token = form["token"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !token.isEmpty else {
                    return Self.http(400, html: Self.tmdbForm(sessionToken: submitted, error: "Jeton vide"))
                }
                session.consume(submitted)
                Task { @MainActor in
                    self.onToken?(token)
                    self.stop()
                }
                return Self.http(200, html: Self.donePage)
            case .iptv:
                guard let payload = Self.iptvPayload(from: form) else {
                    return Self.http(400, html: Self.iptvForm(sessionToken: submitted, error: "Champs incomplets ou URL invalide"))
                }
                session.consume(submitted)
                Task { @MainActor in
                    self.onToken?(payload)
                    self.stop()
                }
                return Self.http(200, html: Self.donePage)
            }
        }

        let displayToken = queryToken ?? session.tokenSnapshot()
        switch kind {
        case .tmdb: return Self.http(200, html: Self.tmdbForm(sessionToken: displayToken, error: nil))
        case .iptv: return Self.http(200, html: Self.iptvForm(sessionToken: displayToken, error: nil))
        }
    }

    private nonisolated static func queryValue(_ name: String, in pathAndQuery: String) -> String? {
        guard let qIndex = pathAndQuery.firstIndex(of: "?") else { return nil }
        let query = String(pathAndQuery[pathAndQuery.index(after: qIndex)...])
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2, kv[0] == name else { continue }
            return kv[1].removingPercentEncoding ?? kv[1]
        }
        return nil
    }

    private nonisolated static func iptvPayload(from form: [String: String]) -> String? {
        let mode = (form["mode"] ?? "xtream").lowercased()
        let encoder = JSONEncoder()
        let epg = form["epg"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == "m3u" {
            let url = form["playlist"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !url.isEmpty, URL(string: url) != nil else { return nil }
            var creds: [String: String] = ["kind": "m3u", "playlistURL": url]
            if let epg, !epg.isEmpty, URL(string: epg) != nil { creds["epgURL"] = epg }
            guard let data = try? encoder.encode(creds), let raw = String(data: data, encoding: .utf8) else { return nil }
            return raw
        }
        let base = form["base"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let user = form["username"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pass = form["password"] ?? ""
        guard !base.isEmpty, !user.isEmpty, !pass.isEmpty, URL(string: base) != nil else { return nil }
        var creds: [String: String] = [
            "kind": "xtream",
            "baseURL": base,
            "username": user,
            "password": pass,
        ]
        if let epg, !epg.isEmpty, URL(string: epg) != nil { creds["epgURL"] = epg }
        guard let data = try? encoder.encode(creds), let raw = String(data: data, encoding: .utf8) else { return nil }
        return raw
    }

    private nonisolated static func parseForm(_ body: String) -> [String: String] {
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

    private nonisolated static func http(_ status: Int, html: String) -> Data {
        let reason: String
        switch status {
        case 200: reason = "OK"
        case 400: reason = "Bad Request"
        case 403: reason = "Forbidden"
        case 413: reason = "Payload Too Large"
        default: reason = "Error"
        }
        let body = Data(html.utf8)
        let head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }

    private nonisolated static func errorPage(_ message: String) -> String {
        """
        <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Erreur</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1>
        <p style="color:#c44">\(htmlEscape(message))</p>
        <p style="opacity:.6;font-size:13px">Rescannez le QR sur l’Apple TV pour recommencer.</p>
        </body></html>
        """
    }

    private nonisolated static func tmdbForm(sessionToken: String, error: String?) -> String {
        let k = htmlEscape(sessionToken)
        let err = error.map { "<p style=\"color:#c44\">\(htmlEscape($0))</p>" } ?? ""
        return """
        <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — TMDB</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1>
        <p>Collez votre jeton d’accès en lecture TMDB (Bearer). Il est stocké uniquement dans le trousseau de l’Apple TV.</p>
        \(err)
        <form method="POST" action="/save">
          <input type="hidden" name="k" value="\(k)" />
          <input name="token" type="password" placeholder="eyJ…" style="width:100%;padding:12px;font-size:16px" autocomplete="off" />
          <button type="submit" style="margin-top:12px;padding:12px 20px;font-size:16px">Enregistrer</button>
        </form>
        <p style="opacity:.6;font-size:13px;margin-top:24px">This product uses the TMDB API but is not endorsed or certified by TMDB.</p>
        </body></html>
        """
    }

    private nonisolated static func iptvForm(sessionToken: String, error: String?) -> String {
        let k = htmlEscape(sessionToken)
        let err = error.map { "<p style=\"color:#c44\">\(htmlEscape($0))</p>" } ?? ""
        return """
        <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — IPTV</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD IPTV</h1>
        <p>Identifiants stockés uniquement dans le trousseau de l’Apple TV.</p>
        \(err)
        <form method="POST" action="/save" style="display:grid;gap:10px">
          <input type="hidden" name="k" value="\(k)" />
          <label>Mode
            <select name="mode" style="width:100%;padding:10px;font-size:16px">
              <option value="xtream">Xtream Codes</option>
              <option value="m3u">M3U / M3U Plus</option>
            </select>
          </label>
          <input name="base" placeholder="URL serveur Xtream (http://host:port)" style="width:100%;padding:12px;font-size:16px" />
          <input name="username" placeholder="Utilisateur Xtream" style="width:100%;padding:12px;font-size:16px" autocomplete="off" />
          <input name="password" type="password" placeholder="Mot de passe Xtream" style="width:100%;padding:12px;font-size:16px" autocomplete="off" />
          <input name="playlist" placeholder="URL playlist M3U (si mode M3U)" style="width:100%;padding:12px;font-size:16px" />
          <input name="epg" placeholder="URL guide XMLTV (optionnel, sinon url-tvg de la playlist)" style="width:100%;padding:12px;font-size:16px" />
          <button type="submit" style="margin-top:8px;padding:12px 20px;font-size:16px">Enregistrer</button>
        </form>
        </body></html>
        """
    }

    private nonisolated static func htmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private nonisolated static let donePage = """
    <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>OK</title>
    <body style="font-family:system-ui;background:#111;color:#eee;padding:24px">
    <h1>Enregistré</h1><p>Vous pouvez revenir à l’Apple TV.</p></body></html>
    """
}

/// Jeton + kind accessibles depuis la queue Network.
private final class PairingSession: @unchecked Sendable {
    private let lock = NSLock()
    private var token = ""
    private var kind: LocalPairingServer.Kind = .tmdb

    func reset(kind: LocalPairingServer.Kind, token: String) {
        lock.withLock {
            self.kind = kind
            self.token = token
        }
    }

    func clear() {
        lock.withLock { token = "" }
    }

    func tokenSnapshot() -> String {
        lock.withLock { token }
    }

    func kindSnapshot() -> LocalPairingServer.Kind {
        lock.withLock { kind }
    }

    func matches(_ submitted: String) -> Bool {
        lock.withLock { !submitted.isEmpty && !token.isEmpty && submitted == token }
    }

    func consume(_ submitted: String) {
        lock.withLock {
            guard submitted == token else { return }
            token = ""
        }
    }
}
