import StremioKit
import SwiftUI
import UIKit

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

    static var isConfigured: Bool { !(token ?? "").isEmpty }
}

struct TMDBPairingPanel: View {
    @StateObject private var server = LocalPairingServer()
    @State private var qr: UIImage?
    var onSaved: () -> Void = {}

    var body: some View {
        VStack(spacing: Theme.px(20)) {
            Text(L("Jeton TMDB"))
                .font(Theme.font(Theme.xl, .semibold))
            Text(L("Scannez ce QR avec votre téléphone (même Wi‑Fi), collez le jeton Bearer TMDB, puis validez. Rien n’est tapé à la télécommande."))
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
            Text(L("This product uses the TMDB API but is not endorsed or certified by TMDB."))
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.px(24))
        .onAppear {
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
