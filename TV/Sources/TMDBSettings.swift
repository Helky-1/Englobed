import StremioKit
import SwiftUI
import UIKit

/// Jeton TMDB : Keychain (QR) prioritaire, sinon secret de build `TMDB_BEARER_TOKEN` (Info.plist / env).
enum TMDBAuth {
    static let infoPlistKey = "TMDBBearerToken"
    static let environmentKey = "TMDB_BEARER_TOKEN"

    static func resolvedToken(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String? {
        // QR/Keychain si présent, sinon secret de build `TMDB_BEARER_TOKEN` (Info.plist / env).
        sanitize(TMDBKeychain.token)
            ?? sanitize(bundle.object(forInfoDictionaryKey: infoPlistKey) as? String)
            ?? sanitize(environment[environmentKey])
    }

    static var isConfigured: Bool { resolvedToken() != nil }

    /// Jeton collé via QR — effaçable dans Réglages (le secret de build reste).
    static var hasKeychainToken: Bool { sanitize(TMDBKeychain.token) != nil }

    /// True si le jeton actif vient du secret de build (pas seulement du Keychain).
    static var hasBakedSecret: Bool {
        sanitize(Bundle.main.object(forInfoDictionaryKey: infoPlistKey) as? String) != nil
            || sanitize(ProcessInfo.processInfo.environment[environmentKey]) != nil
    }

    static func sanitize(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.contains("$(")
        else { return nil }
        return trimmed
    }
}

enum TMDBKeychain {
    static let key = "tmdb.bearer"

    static var token: String? {
        get { Keychain.read(key) }
        set {
            if let newValue, !newValue.isEmpty {
                Keychain.write(key, newValue)
            } else {
                Keychain.delete(key)
            }
        }
    }

    static var isConfigured: Bool { TMDBAuth.isConfigured }
}

struct TMDBPairingPanel: View {
    @State private var server = LocalPairingServer()
    @State private var qr: UIImage?
    var onSaved: () -> Void = {}

    var body: some View {
        VStack(spacing: EnglobedDesign.space24) {
            Text(L("TMDB token"))
                .font(EnglobedDesign.font(.title3, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
            Text(L("Scan this QR code with your phone (same Wi‑Fi), paste the TMDB bearer token, then validate. Nothing is entered with the remote."))
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 800)
                .fixedSize(horizontal: false, vertical: true)
            SettingsQRCodeView(
                image: qr,
                url: server.pairURL?.absoluteString,
                code: nil
            )
            if let err = server.lastError {
                ErrorText(text: err)
            }
            Text(L("This product uses the TMDB API but is not endorsed or certified by TMDB."))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: "tmdb-pairing") {
            server.start(kind: .tmdb) { token in
                TMDBKeychain.token = token
                onSaved()
            }
            refreshQR()
        }
        .onChange(of: server.pairURL?.absoluteString) { _, _ in refreshQR() }
        .onDisappear { server.stop() }
    }

    private func refreshQR() {
        guard let link = server.pairURL?.absoluteString else { return }
        qr = QRCodeImage.make(from: link)
    }
}
