import IPTVKit
import SwiftUI
import UIKit

enum IPTVKeychain {
    static let key = "iptv.credentials"

    static var credentials: IPTVCredentials? {
        get {
            guard let raw = Keychain.read(key), let data = raw.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(IPTVCredentials.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue),
               let raw = String(data: data, encoding: .utf8) {
                Keychain.write(key, raw)
            } else {
                Keychain.delete(key)
            }
        }
    }

    static var isConfigured: Bool { credentials?.isComplete == true }
}

struct IPTVPairingPanel: View {
    @StateObject private var server = LocalPairingServer()
    @State private var qr: UIImage?
    var onSaved: () -> Void = {}

    var body: some View {
        VStack(spacing: Theme.px(20)) {
            Text(L("Compte IPTV"))
                .font(Theme.font(Theme.xl, .semibold))
            Text(L("Scannez ce QR (même Wi‑Fi), choisissez Xtream ou M3U, saisissez les identifiants. Ils restent dans le trousseau de l’Apple TV. Live TV s’ouvrira après validation Stremio."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(560))
            if let qr {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Theme.px(240), height: Theme.px(240))
                    .padding(Theme.px(12))
                    .background(RoundedRectangle(cornerRadius: Theme.px(12)).fill(.white))
            } else {
                ProgressView()
            }
            if let url = server.pairURL {
                Text(url.absoluteString)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
            }
            if let err = server.lastError {
                ErrorText(text: err)
            }
        }
        .padding(Theme.px(24))
        .onAppear {
            server.start(kind: .iptv) { payload in
                if let data = payload.data(using: .utf8),
                   let creds = try? JSONDecoder().decode(IPTVCredentials.self, from: data),
                   creds.isComplete {
                    IPTVKeychain.credentials = creds
                    onSaved()
                }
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
