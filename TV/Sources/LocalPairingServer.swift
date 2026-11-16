import Darwin
import Foundation
import Network

/// Mini serveur HTTP local pour saisir un secret (jeton TMDB, plus tard IPTV) depuis le téléphone via QR.
@MainActor
final class LocalPairingServer: ObservableObject {
    enum Kind: String {
        case tmdb = "tmdb"
    }

    @Published private(set) var isRunning = false
    @Published private(set) var pairURL: URL?
    @Published private(set) var lastError: String?

    private var listener: NWListener?
    private var kind: Kind = .tmdb
    private var onToken: ((String) -> Void)?

    func start(kind: Kind, onToken: @escaping (String) -> Void) {
        stop()
        self.kind = kind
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
                self?.handle(connection)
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
        // Prefers the Apple TV's LAN address when available.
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

    private func handle(_ connection: NWConnection) {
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
            let token = Self.parseForm(body)["token"]?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !token.isEmpty {
                Task { @MainActor in
                    self.onToken?(token)
                    self.stop()
                }
                return Self.http(200, html: Self.donePage)
            }
            return Self.http(400, html: Self.formPage(error: "Jeton vide"))
        }

        return Self.http(200, html: Self.formPage(error: nil))
    }

    private static func parseForm(_ body: String) -> [String: String] {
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

    private static func http(_ status: Int, html: String) -> Data {
        let body = Data(html.utf8)
        let head = "HTTP/1.1 \(status) OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }

    private static func formPage(error: String?) -> String {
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

    private static let donePage = """
    <!doctype html><html lang="fr"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>OK</title>
    <body style="font-family:system-ui;background:#111;color:#eee;padding:24px">
    <h1>Enregistré</h1><p>Vous pouvez revenir à l’Apple TV.</p></body></html>
    """
}
