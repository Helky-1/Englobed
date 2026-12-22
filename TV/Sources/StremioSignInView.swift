import CoreImage
import CoreImage.CIFilterBuiltins
import StremioKit
import SwiftUI
import UIKit

/// Connexion Stremio uniquement par QR code (annexe A.2). TTL 10 minutes, poll toutes les 2 s.
struct StremioSignInView: View {
    @Environment(Session.self) private var session

    @State private var code: String?
    @State private var link: String?
    @State private var qrImage: UIImage?
    @State private var error: String?
    @State private var expired = false
    @State private var startedAt: Date?
    @State private var pollTask: Task<Void, Never>?
    @State private var creating = false

    private static let lifetime: TimeInterval = 10 * 60

    var body: some View {
        ZStack {
            WelcomeBackground()
            VStack(spacing: Theme.px(28)) {
                BrandLogo(height: Theme.px(64))
                Text(L("Connexion Stremio"))
                    .font(Theme.font(Theme.xl2, .semibold))
                    .foregroundStyle(Theme.gray200)
                Text(L("Scannez ce QR code avec votre téléphone pour lier votre compte Stremio."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: Theme.px(560))

                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Theme.px(280), height: Theme.px(280))
                        .padding(Theme.px(16))
                        .background(.white, in: .rect(cornerRadius: Theme.px(12)))
                } else if creating {
                    ProgressView()
                        .frame(width: Theme.px(280), height: Theme.px(280))
                }

                if let code {
                    Text(code)
                        .font(Theme.font(40, .bold))
                        .monospacedDigit()
                        .kerning(Theme.px(6))
                        .foregroundStyle(.white)
                }

                if expired {
                    Text(L("Ce code a expiré."))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45))
                    Button(L("Réessayer")) { Task { await start() } }
                        .buttonStyle(PrimaryPillStyle())
                } else if code != nil {
                    Text(L("En attente de validation sur le téléphone…"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }

                ErrorText(text: error)

                Button(L("Continue without Stremio")) {
                    session.continueAsGuest()
                }
                .buttonStyle(SecondaryPillStyle())
                .accessibilityHint(L("Opens the YouTube link player without a Stremio account."))
            }
            .foregroundStyle(.white)
        }
        .task { await start() }
        .onDisappear { pollTask?.cancel() }
    }

    private func start() async {
        pollTask?.cancel()
        error = nil
        expired = false
        code = nil
        link = nil
        qrImage = nil
        creating = true
        defer { creating = false }

        do {
            let created = try await session.auth.createLinkCode()
            code = created.code
            link = created.link
            qrImage = QRCodeImage.make(from: created.link)
            startedAt = Date()
            pollTask = Task { await poll(code: created.code) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func poll(code: String) async {
        let auth = session.auth
        while !Task.isCancelled {
            if let startedAt, Date().timeIntervalSince(startedAt) >= Self.lifetime {
                expired = true
                return
            }
            do {
                let key = try await auth.readLink(code: code)
                var email: String?
                if let user = try? await auth.getUser(authKey: key) {
                    email = user.email
                    // Ne jamais journaliser authKey / e-mail en clair au-delà du nécessaire.
                    AppLog.info("session", "profil Stremio récupéré")
                }
                session.signIn(authKey: key, email: email)
                return
            } catch let error as StremioAPIError where error.isPendingLink {
                // Pas encore validé — continuer.
            } catch is CancellationError {
                return
            } catch {
                self.error = error.localizedDescription
                expired = true
                return
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }
}

enum QRCodeImage {
    static func make(from string: String, scale: CGFloat = 10) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
