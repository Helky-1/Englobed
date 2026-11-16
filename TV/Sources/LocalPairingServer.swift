import Darwin
import Foundation
import Network

/// Mini serveur HTTP local pour saisir un secret (jeton TMDB, credentials IPTV) depuis le téléphone via QR.
@MainActor
final class LocalPairingServer: ObservableObject {
    enum Kind: String {
        case tmdb
        case iptv
    }

    @Published private(set) var isRunning = false
    @Published private(set) var pairURL: URL?
    @Published private(set) var lastError: String?

    private var listener: NWListener?
    /// Lu depuis le thread réseau des connexions ; écrit uniquement dans `start`/`stop`.
    private nonisolated(unsafe) var activeKind: Kind = .tmdb
    private var onToken: ((String) -> Void)?

    func start(kind: Kind, onToken: @escaping (String) -> Void) {
        stop()
        activeKind = kind
        self.onToken = onToken
        lastError = nil
        do {
            let params = NWParameters.tcp
            let listener = try NWListener(using: params, on: 8787)
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    switch state {
                    case .ready:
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
            pairURL = makePairURL()
            isRunning = true
        } catch {
            lastError = error.localizedDescription
            isRunning = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        pairURL = nil
        onToken = nil
    }

    private func makePairURL() -> URL? {
        let host = firstLANAddress() ?? "apple-tv.local"
        return URL(string: "http://\(host):8787/")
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

    /// Appelé depuis le callback Network (hors MainActor).
    private nonisolated func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64_000) { [weak self] data, _, _, _ in
            guard let self, let data, let request = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            let response = self.respond(to: request)
            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private nonisolated func respond(to request: String) -> Data {
        let lines = request.split(separator: "\r\n", omittingEmptySubsequences: false)
        let first = lines.first.map(String.init) ?? ""
        let parts = first.split(separator: " ")
        let method = parts.first.map(String.init) ?? "GET"
        let path = parts.dropFirst().first.map(String.init) ?? "/"

        if method == "POST", path.hasPrefix("/save") {
            let body = request.components(separatedBy: "\r\n\r\n").last ?? ""
            let form = Self.parseForm(body)
            switch activeKind {
            case .tmdb:
                let token = form["token"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !token.isEmpty {
                    Task { @MainActor in
                        self.onToken?(token)
                        self.stop()
                    }
                    return Self.http(200, html: Self.donePage)
                }
                return Self.http(400, html: Self.tmdbForm(error: "Jeton vide"))
            case .iptv:
                if let payload = Self.iptvPayload(from: form) {
                    Task { @MainActor in
                        self.onToken?(payload)
                        self.stop()
                    }
                    return Self.http(200, html: Self.donePage)
                }
                return Self.http(400, html: Self.iptvForm(error: "Champs incomplets ou URL invalide"))
            }
        }

        switch activeKind {
        case .tmdb: return Self.http(200, html: Self.tmdbForm(error: nil))
        case .iptv: return Self.http(200, html: Self.iptvForm(error: nil))
        }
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
        let body = Data(html.utf8)
        let head = "HTTP/1.1 \(status) OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }

    private nonisolated static func tmdbForm(error: String?) -> String {
        let err = error.map { "<p style=\"color:#c44\">\($0)</p>" } ?? ""
        return """
        <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — TMDB</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1>
        <p>Collez votre jeton d’accès en lecture TMDB (Bearer). Il est stocké uniquement dans le trousseau de l’Apple TV.</p>
        \(err)
        <form method="POST" action="/save">
          <input name="token" type="password" placeholder="eyJ…" style="width:100%;padding:12px;font-size:16px" autocomplete="off" />
          <button type="submit" style="margin-top:12px;padding:12px 20px;font-size:16px">Enregistrer</button>
        </form>
        <p style="opacity:.6;font-size:13px;margin-top:24px">This product uses the TMDB API but is not endorsed or certified by TMDB.</p>
        </body></html>
        """
    }

    private nonisolated static func iptvForm(error: String?) -> String {
        let err = error.map { "<p style=\"color:#c44\">\($0)</p>" } ?? ""
        return """
        <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — IPTV</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD IPTV</h1>
        <p>Identifiants stockés uniquement dans le trousseau de l’Apple TV.</p>
        \(err)
        <form method="POST" action="/save" style="display:grid;gap:10px">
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

    private nonisolated static let donePage = """
    <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>OK</title>
    <body style="font-family:system-ui;background:#111;color:#eee;padding:24px">
    <h1>Enregistré</h1><p>Vous pouvez revenir à l’Apple TV.</p></body></html>
    """
}
