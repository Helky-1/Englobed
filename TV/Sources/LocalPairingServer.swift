import Darwin
import EnglobeDCore
import Foundation
import IPTVKit
import Network
import Observation
import Security

/// Mini serveur HTTP local pour saisir un secret (jeton TMDB, credentials IPTV) depuis le téléphone via QR.
///
/// Contrat pairing :
/// 1. `start` ouvre un port TCP éphémère (OS) + jeton session à usage unique (`k`, 6 caractères).
/// 2. Le QR encode `http://host:port/?k=<jeton>` — le formulaire GET n’est servi qu’avec un `k` valide
///    dans la requête (jamais injecté depuis le serveur).
/// 3. `POST /save` exige `Content-Type: application/x-www-form-urlencoded` et un `k` valide ;
///    le jeton n’est consommé qu’après succès.
/// 4. Fenêtre max `pairingWindow` (3 min), puis `stop` automatique.
/// 5. Corps borné : `Content-Length` respecté, plafond 8 KiB (requête totale ≤ 16 KiB).
/// 6. Après 5 jetons invalides cumulés → `stop` + `lastError`.
@Observable
@MainActor
final class LocalPairingServer {
    enum Kind: String {
        case tmdb
        case iptv
    }

    static let pairingWindow: TimeInterval = PairingHTTP.pairingWindowSeconds
    private static let maxBodyBytes = PairingHTTP.maxBodyBytes
    private static let maxRequestBytes = PairingHTTP.maxRequestBytes
    private static let maxConcurrentConnections = PairingHTTP.maxConcurrentConnections
    private static let idleTimeoutSeconds = PairingHTTP.idleTimeoutSeconds

    private(set) var isRunning = false
    private(set) var pairURL: URL?
    private(set) var lastError: String?

    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var timeoutTask: Task<Void, Never>?
    @ObservationIgnored private var boundPort: NWEndpoint.Port?
    @ObservationIgnored private var onToken: ((String) -> Void)?
    /// État partagé avec les callbacks Network (hors MainActor).
    @ObservationIgnored private nonisolated let session = PairingSession()
    @ObservationIgnored private nonisolated let connectionGate = PairingConnectionGate(max: PairingHTTP.maxConcurrentConnections)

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
        var candidates: [(name: String, address: String)] = []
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
                let name = String(cString: interface.pointee.ifa_name)
                candidates.append((name: name, address: ip))
            }
        }
        return PrivateLANAddress.preferredAddress(from: candidates)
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
        guard connectionGate.tryEnter() else {
            connection.cancel()
            return
        }
        connection.start(queue: .global(qos: .userInitiated))
        let finisher = PairingConnectionFinisher(gate: connectionGate)
        finisher.idle = Task { [weak connection] in
            try? await Task.sleep(for: .seconds(Self.idleTimeoutSeconds))
            guard !Task.isCancelled else { return }
            connection?.cancel()
        }
        receiveRequest(connection: connection, buffer: Data(), finisher: finisher)
    }

    private nonisolated func receiveRequest(connection: NWConnection, buffer: Data, finisher: PairingConnectionFinisher) {
        if buffer.count > Self.maxRequestBytes {
            connection.send(content: Self.http(413, html: Self.errorPage("Requête trop grande")), completion: .contentProcessed { _ in
                finisher.finish(connection)
            })
            return
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { [weak self] data, _, isComplete, error in
            guard let self else {
                finisher.finish(connection)
                return
            }
            if error != nil {
                finisher.finish(connection)
                return
            }
            var next = buffer
            if let data, !data.isEmpty {
                next.append(data)
            }
            if next.count > Self.maxRequestBytes {
                connection.send(content: Self.http(413, html: Self.errorPage("Requête trop grande")), completion: .contentProcessed { _ in
                    finisher.finish(connection)
                })
                return
            }
            guard let headerEnd = Self.headerTerminatorRange(in: next) else {
                if isComplete {
                    finisher.finish(connection)
                    return
                }
                self.receiveRequest(connection: connection, buffer: next, finisher: finisher)
                return
            }
            let headerData = next.subdata(in: 0..<headerEnd.lowerBound)
            guard let headerText = String(data: headerData, encoding: .utf8) else {
                finisher.finish(connection)
                return
            }
            let contentLength = PairingHTTP.contentLength(from: headerText) ?? 0
            if contentLength < 0 || contentLength > Self.maxBodyBytes {
                connection.send(content: Self.http(413, html: Self.errorPage("Corps trop grand")), completion: .contentProcessed { _ in
                    finisher.finish(connection)
                })
                return
            }
            let bodyStart = headerEnd.upperBound
            let have = next.count - bodyStart
            if have < contentLength {
                if isComplete {
                    finisher.finish(connection)
                    return
                }
                self.receiveRequest(connection: connection, buffer: next, finisher: finisher)
                return
            }
            let bodyData = contentLength > 0
                ? next.subdata(in: bodyStart..<(bodyStart + contentLength))
                : Data()
            let bodyText = String(data: bodyData, encoding: .utf8) ?? ""
            let response = self.respond(headers: headerText, body: bodyText)
            connection.send(content: response, completion: .contentProcessed { _ in
                finisher.finish(connection)
            })
        }
    }

    private nonisolated static func headerTerminatorRange(in data: Data) -> Range<Int>? {
        let needle = Data("\r\n\r\n".utf8)
        return data.range(of: needle)
    }

    private nonisolated func respond(headers: String, body: String) -> Data {
        let request = PairingHTTP.parseRequestLine(from: headers)
        let queryToken = PairingHTTP.queryValue("k", in: request.pathAndQuery)
        let kind = session.kindSnapshot()

        if request.method == "POST", request.path.hasPrefix("/save") {
            guard PairingHTTP.isFormURLEncoded(contentType: PairingHTTP.contentType(from: headers)) else {
                return Self.http(415, html: Self.errorPage("Content-Type invalide"))
            }
            let form = PairingHTTP.parseForm(body)
            let submitted = (form["k"] ?? queryToken ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard session.matches(submitted) else {
                handleInvalidToken()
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

        switch PairingHTTP.authorizeGET(queryToken: queryToken, sessionToken: session.tokenSnapshot()) {
        case .allowForm(let token):
            switch kind {
            case .tmdb: return Self.http(200, html: Self.tmdbForm(sessionToken: token, error: nil))
            case .iptv: return Self.http(200, html: Self.iptvForm(sessionToken: token, error: nil))
            }
        case .forbidden(let countAsInvalidToken):
            if countAsInvalidToken {
                handleInvalidToken()
            }
            return Self.http(403, html: Self.errorPage("Scannez le QR code affiché sur la TV"))
        }
    }

    private nonisolated func handleInvalidToken() {
        if session.recordInvalidToken() {
            Task { @MainActor in
                self.lastError = L("Trop de tentatives, relancez le pairing")
                self.stop()
            }
        }
    }

    private nonisolated static func iptvPayload(from form: [String: String]) -> String? {
        let mode = (form["mode"] ?? "xtream").lowercased()
        let encoder = JSONEncoder()
        let epgRaw = form["epg"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let epg = (epgRaw?.isEmpty == false && URL(string: epgRaw!) != nil) ? epgRaw : nil
        if mode == "m3u" {
            let url = form["playlist"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !url.isEmpty, URL(string: url) != nil else { return nil }
            let creds = IPTVCredentials(kind: .m3u, playlistURL: url, epgURL: epg)
            guard let data = try? encoder.encode(creds), let raw = String(data: data, encoding: .utf8) else { return nil }
            return raw
        }
        let base = form["base"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let user = form["username"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pass = form["password"] ?? ""
        guard !base.isEmpty, !user.isEmpty, !pass.isEmpty, URL(string: base) != nil else { return nil }
        let alternates = (form["alternate"] ?? "")
            .split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && URL(string: $0) != nil }
        let creds = IPTVCredentials(
            kind: .xtream,
            baseURL: base,
            username: user,
            password: pass,
            epgURL: epg,
            alternateBaseURLs: alternates
        )
        guard let data = try? encoder.encode(creds), let raw = String(data: data, encoding: .utf8) else { return nil }
        return raw
    }

    private nonisolated static func http(_ status: Int, html: String) -> Data {
        let reason = PairingHTTP.reasonPhrase(for: status)
        let body = Data(html.utf8)
        var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        for (name, value) in PairingHTTP.securityHeaders {
            head += "\(name): \(value)\r\n"
        }
        head += "\r\n"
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
          <input name="alternate" placeholder="URL secours Xtream (optionnel, virgule ou ligne)" style="width:100%;padding:12px;font-size:16px" />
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
    private var attempts = PairingAttemptLimiter()

    func reset(kind: LocalPairingServer.Kind, token: String) {
        lock.withLock {
            self.kind = kind
            self.token = token
            self.attempts.reset()
        }
    }

    func clear() {
        lock.withLock {
            token = ""
            attempts.reset()
        }
    }

    func tokenSnapshot() -> String {
        lock.withLock { token }
    }

    func kindSnapshot() -> LocalPairingServer.Kind {
        lock.withLock { kind }
    }

    func matches(_ submitted: String) -> Bool {
        lock.withLock {
            !submitted.isEmpty && !token.isEmpty && ConstantTime.equal(submitted, token)
        }
    }

    func consume(_ submitted: String) {
        lock.withLock {
            guard ConstantTime.equal(submitted, token) else { return }
            token = ""
        }
    }

    /// `true` si le plafond d’échecs est atteint.
    func recordInvalidToken() -> Bool {
        lock.withLock { attempts.recordInvalidToken() }
    }
}

/// Plafond de connexions simultanées (anti-slowloris / flood).
private final class PairingConnectionGate: @unchecked Sendable {
    private let lock = NSLock()
    private let max: Int
    private var active = 0

    init(max: Int) {
        self.max = max
    }

    func tryEnter() -> Bool {
        lock.withLock {
            guard active < max else { return false }
            active += 1
            return true
        }
    }

    func leave() {
        lock.withLock {
            active = Swift.max(0, active - 1)
        }
    }
}

/// Garantit un seul `leave` + cancel idle par connexion (timeout / erreur / réponse).
private final class PairingConnectionFinisher: @unchecked Sendable {
    private let lock = NSLock()
    private let gate: PairingConnectionGate
    private var done = false
    var idle: Task<Void, Never>?

    init(gate: PairingConnectionGate) {
        self.gate = gate
    }

    func finish(_ connection: NWConnection) {
        let shouldLeave: Bool = lock.withLock {
            guard !done else { return false }
            done = true
            return true
        }
        guard shouldLeave else { return }
        idle?.cancel()
        gate.leave()
        connection.cancel()
    }
}
