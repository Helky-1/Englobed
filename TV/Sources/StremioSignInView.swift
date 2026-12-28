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
    @State private var retryToken = 0

    private static let lifetime: TimeInterval = 10 * 60
    @Namespace private var scope

    var body: some View {
        ZStack {
            WelcomeBackground()
            VStack(spacing: EnglobedTheme.Design.space24) {
                BrandLogo(height: 64)
                Text(L("Connexion Stremio"))
                    .font(EnglobedTheme.Design.font(.title2, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Scannez ce QR code avec votre téléphone pour lier votre compte Stremio."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 800)
                    .fixedSize(horizontal: false, vertical: true)

                SettingsQRCodeView(
                    image: qrImage,
                    url: nil,
                    code: code,
                    showsLoading: creating
                )

                if expired {
                    ErrorText(text: L("Ce code a expiré."))
                } else if code != nil {
                    Text(L("En attente de validation sur le téléphone…"))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ErrorText(text: error)

                HStack(spacing: EnglobedTheme.Design.space16) {
                    if expired {
                        Button(L("Réessayer")) { retryToken &+= 1 }
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space8)
                            .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                            .prefersDefaultFocus(true, in: scope)
                    }
                    Button(L("Continue without Stremio")) {
                        session.continueAsGuest()
                    }
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                    .prefersDefaultFocus(!expired, in: scope)
                    .accessibilityHint(L("Opens the YouTube link player without a Stremio account."))
                }
            }
            .padding(EnglobedTheme.Design.space64)
            .frame(maxWidth: 1100)
            .background {
                Color.clear.englobedGlass(
                    shape: RoundedRectangle(
                        cornerRadius: EnglobedTheme.Design.panelRadius,
                        style: .continuous
                    )
                )
            }
            .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
            .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .focusScope(scope)
        }
        .task(id: retryToken) { await start() }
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
