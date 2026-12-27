import EnglobeDCore
import Foundation
import IPTVKit
import YouTubeMusicKit

extension LocalPairingServer {
    nonisolated func respond(headers: String, body: Data) -> Data {
        let request = PairingHTTP.parseRequestLine(from: headers)
        let queryToken = PairingHTTP.queryValue("k", in: request.pathAndQuery)
        switch session.kindSnapshot() {
        case .youtubeDataExport:
            return respondToExport(request: request, queryToken: queryToken)
        case .youtubeDataImport:
            return respondToImport(headers: headers, request: request, queryToken: queryToken, body: body)
        case .tmdb, .iptv:
            return respondToCredentialPairing(headers: headers, request: request, queryToken: queryToken, body: body)
        }
    }

    private nonisolated func respondToCredentialPairing(
        headers: String,
        request: PairingHTTP.RequestLine,
        queryToken: String?,
        body: Data
    ) -> Data {
        let kind = session.kindSnapshot()
        let bodyText = String(data: body, encoding: .utf8) ?? ""
        if request.method == "POST", request.path.hasPrefix("/save") {
            guard PairingHTTP.isFormURLEncoded(contentType: PairingHTTP.contentType(from: headers)) else {
                return Self.http(415, html: Self.errorPage("Content-Type invalide"))
            }
            let form = PairingHTTP.parseForm(bodyText)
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
            default:
                return Self.http(404, html: Self.errorPage(L("Unknown route")))
            }
        }

        return authorizedGET(queryToken) { token in
            switch kind {
            case .tmdb:
                return Self.http(200, html: Self.tmdbForm(sessionToken: token, error: nil))
            case .iptv:
                return Self.http(200, html: Self.iptvForm(sessionToken: token, error: nil))
            default:
                return Self.http(404, html: Self.errorPage(L("Unknown route")))
            }
        }
    }

    private nonisolated func respondToExport(
        request: PairingHTTP.RequestLine,
        queryToken: String?
    ) -> Data {
        guard request.method == "GET" else {
            return Self.http(405, html: Self.errorPage(L("Invalid method")))
        }
        switch request.path {
        case "/":
            return authorizedGET(queryToken) { token in
                Self.http(200, html: Self.youtubeExportPage(sessionToken: token))
            }
        case "/youtube-local-data/export":
            return authorizedGET(queryToken) { token in
                guard let data = self.session.exportDataSnapshot() else {
                    return Self.http(503, html: Self.errorPage(L("Export unavailable")))
                }
                self.session.consume(token)
                Task { @MainActor in
                    self.onExported?()
                    self.stop()
                }
                return Self.httpData(
                    200,
                    data: data,
                    contentType: "application/json; charset=utf-8",
                    contentDisposition: "attachment; filename=\"englobed-youtube-backup.json\""
                )
            }
        default:
            return Self.http(404, html: Self.errorPage(L("Unknown route")))
        }
    }

    private nonisolated func respondToImport(
        headers: String,
        request: PairingHTTP.RequestLine,
        queryToken: String?,
        body: Data
    ) -> Data {
        if request.method == "GET", request.path == "/" {
            return authorizedGET(queryToken) { token in
                Self.http(200, html: Self.youtubeImportForm(sessionToken: token, error: nil))
            }
        }
        guard request.method == "POST", request.path == "/youtube-local-data/import" else {
            return Self.http(404, html: Self.errorPage(L("Unknown route")))
        }
        guard let queryToken, session.matches(queryToken) else {
            handleInvalidToken()
            return Self.http(403, html: Self.errorPage("Session de pairing invalide ou expirée"))
        }
        let contentType = PairingHTTP.contentType(from: headers)
        guard PairingHTTP.isMultipartFormData(contentType: contentType) else {
            return Self.http(415, html: Self.errorPage("Content-Type invalide"))
        }
        guard let fields = PairingHTTP.parseMultipart(body: body, contentType: contentType),
              fields.count == 2,
              let tokenData = fields["k"],
              let submitted = String(data: tokenData, encoding: .utf8),
              submitted == queryToken,
              let file = fields["file"] else {
            return Self.http(400, html: Self.youtubeImportForm(
                sessionToken: queryToken,
                error: L("Invalid backup file. Your existing data was kept.")
            ))
        }
        do {
            let snapshot = try YouTubeLocalDataTransfer.decode(file)
            session.consume(queryToken)
            Task { @MainActor in
                self.onSnapshot?(snapshot)
                self.stop()
            }
            return Self.http(200, html: Self.youtubeImportPendingPage)
        } catch {
            return Self.http(400, html: Self.youtubeImportForm(
                sessionToken: queryToken,
                error: L("Invalid backup file. Your existing data was kept.")
            ))
        }
    }

    private nonisolated func authorizedGET(
        _ queryToken: String?,
        action: (String) -> Data
    ) -> Data {
        switch PairingHTTP.authorizeGET(queryToken: queryToken, sessionToken: session.tokenSnapshot()) {
        case .allowForm(let token):
            return action(token)
        case .forbidden(let countAsInvalidToken):
            if countAsInvalidToken {
                handleInvalidToken()
            }
            return Self.http(403, html: Self.errorPage("Scannez le QR code affiché sur la TV"))
        }
    }

    nonisolated static func httpData(
        _ status: Int,
        data: Data,
        contentType: String,
        contentDisposition: String? = nil
    ) -> Data {
        var head = "HTTP/1.1 \(status) \(PairingHTTP.reasonPhrase(for: status))\r\nContent-Type: \(contentType)\r\nContent-Length: \(data.count)\r\nConnection: close\r\n"
        if let contentDisposition {
            head += "Content-Disposition: \(contentDisposition)\r\n"
        }
        for (name, value) in PairingHTTP.securityHeaders {
            head += "\(name): \(value)\r\n"
        }
        head += "\r\n"
        var response = Data(head.utf8)
        response.append(data)
        return response
    }

    private nonisolated static var youtubeImportPendingPage: String {
        """
        <!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1><p>\(htmlEscape(L("Confirm the import on Apple TV.")))</p>
        </body></html>
        """
    }

    private nonisolated static func youtubeExportPage(sessionToken: String) -> String {
        let token = htmlEscape(sessionToken)
        return """
        <!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — \(htmlEscape(L("YouTube local backup")))</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1>
        <p>\(htmlEscape(L("Download the JSON backup. Keep it private: it contains your local viewing data.")))</p>
        <p><a style="color:#8cf" href="/youtube-local-data/export?k=\(token)">\(htmlEscape(L("Download backup")))</a></p>
        </body></html>
        """
    }

    private nonisolated static func youtubeImportForm(sessionToken: String, error: String?) -> String {
        let token = htmlEscape(sessionToken)
        let message = error.map { "<p style=\"color:#c44\">\(htmlEscape($0))</p>" } ?? ""
        return """
        <!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>EnglobeD — \(htmlEscape(L("YouTube local backup")))</title>
        <body style="font-family:system-ui;background:#111;color:#eee;padding:24px;max-width:480px;margin:auto">
        <h1>EnglobeD</h1>
        <p>\(htmlEscape(L("Choose the JSON backup to upload. Nothing changes until you confirm on Apple TV.")))</p>
        \(message)
        <form method="POST" action="/youtube-local-data/import?k=\(token)" enctype="multipart/form-data">
          <input type="hidden" name="k" value="\(token)" />
          <input name="file" type="file" accept="application/json,.json" required style="width:100%;padding:12px;font-size:16px" />
          <button type="submit" style="margin-top:12px;padding:12px 20px;font-size:16px">\(htmlEscape(L("Upload backup")))</button>
        </form>
        </body></html>
        """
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
}
