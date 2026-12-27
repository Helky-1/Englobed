import Darwin
import EnglobeDCore
import Foundation
import Network
import Observation
import Security
import YouTubeMusicKit

/// Mini serveur HTTP local pour le pairing TMDB/IPTV et le transfert YouTube via QR.
///
/// Contrat pairing :
/// 1. `start` ouvre un port TCP éphémère (OS) + jeton session à usage unique (`k`, 6 caractères).
/// 2. Le QR encode `http://host:port/?k=<jeton>` — le formulaire GET n’est servi qu’avec un `k` valide
///    dans la requête (jamais injecté depuis le serveur).
/// 3. `POST /save` exige `Content-Type: application/x-www-form-urlencoded` et un `k` valide ;
///    le jeton n’est consommé qu’après succès.
/// 4. Fenêtre max `pairingWindow` (3 min), puis `stop` automatique.
/// 5. Corps borné : 8 KiB pour TMDB/IPTV, 1 Mio pour la route d’import YouTube dédiée.
/// 6. Après 5 jetons invalides cumulés → `stop` + `lastError`.
@Observable
@MainActor
final class LocalPairingServer {
    enum Kind: String {
        case tmdb
        case iptv
        case youtubeDataExport
        case youtubeDataImport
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
    @ObservationIgnored var onToken: ((String) -> Void)?
    @ObservationIgnored var onSnapshot: ((YouTubeLocalSnapshot) -> Void)?
    @ObservationIgnored var onExported: (() -> Void)?
    /// État partagé avec les callbacks Network (hors MainActor).
    @ObservationIgnored nonisolated let session = PairingSession()
    @ObservationIgnored private nonisolated let connectionGate = PairingConnectionGate(max: PairingHTTP.maxConcurrentConnections)

    func start(kind: Kind, onToken: @escaping (String) -> Void) {
        start(kind: kind, onToken: onToken, onSnapshot: nil, onExported: nil, exportData: nil)
    }

    func startYouTubeDataExport(_ data: Data, onExported: @escaping () -> Void) {
        start(
            kind: .youtubeDataExport,
            onToken: nil,
            onSnapshot: nil,
            onExported: onExported,
            exportData: data
        )
    }

    func startYouTubeDataImport(onSnapshot: @escaping (YouTubeLocalSnapshot) -> Void) {
        start(
            kind: .youtubeDataImport,
            onToken: nil,
            onSnapshot: onSnapshot,
            onExported: nil,
            exportData: nil
        )
    }

    private func start(
        kind: Kind,
        onToken: ((String) -> Void)?,
        onSnapshot: ((YouTubeLocalSnapshot) -> Void)?,
        onExported: (() -> Void)?,
        exportData: Data?
    ) {
        stop()
        session.reset(kind: kind, token: Self.makeSessionToken(), exportData: exportData)
        self.onToken = onToken
        self.onSnapshot = onSnapshot
        self.onExported = onExported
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
        onSnapshot = nil
        onExported = nil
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

    private nonisolated func maximumBodyBytes() -> Int {
        session.kindSnapshot() == .youtubeDataImport
            ? PairingHTTP.maxTransferMultipartBodyBytes
            : Self.maxBodyBytes
    }

    private nonisolated func maximumRequestBytes() -> Int {
        session.kindSnapshot() == .youtubeDataImport
            ? PairingHTTP.maxTransferRequestBytes
            : Self.maxRequestBytes
    }

    private nonisolated func receiveRequest(connection: NWConnection, buffer: Data, finisher: PairingConnectionFinisher) {
        if buffer.count > maximumRequestBytes() {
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
            if next.count > maximumRequestBytes() {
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
            if contentLength < 0 || contentLength > maximumBodyBytes() {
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
            let response = self.respond(headers: headerText, body: bodyData)
            connection.send(content: response, completion: .contentProcessed { _ in
                finisher.finish(connection)
            })
        }
    }

    private nonisolated static func headerTerminatorRange(in data: Data) -> Range<Int>? {
        let needle = Data("\r\n\r\n".utf8)
        return data.range(of: needle)
    }

    nonisolated func handleInvalidToken() {
        if session.recordInvalidToken() {
            Task { @MainActor in
                self.lastError = L("Trop de tentatives, relancez le pairing")
                self.stop()
            }
        }
    }

    nonisolated static func http(_ status: Int, html: String) -> Data {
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

    nonisolated static func errorPage(_ message: String) -> String {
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

    nonisolated static func tmdbForm(sessionToken: String, error: String?) -> String {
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

    nonisolated static func iptvForm(sessionToken: String, error: String?) -> String {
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

    nonisolated static func htmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    nonisolated static let donePage = """
    <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>OK</title>
    <body style="font-family:system-ui;background:#111;color:#eee;padding:24px">
    <h1>Enregistré</h1><p>Vous pouvez revenir à l’Apple TV.</p></body></html>
    """
}
