import SwiftUI
import TwitchKit
import UIKit

/// Device Flow Twitch : QR + code d’activation.
struct TwitchLinkView: View {
    var onLinked: () -> Void
    var onCancel: () -> Void

    @State private var phase: Phase = .requesting
    @State private var pollTask: Task<Void, Never>?
    @State private var qrImage: UIImage?

    private enum Phase {
        case requesting
        case awaiting(code: String, url: String, expiresAt: Date)
        case finishing
        case error(String)
    }

    var body: some View {
        VStack(spacing: Theme.px(28)) {
            Text("Twitch")
                .font(Theme.font(Theme.xl, .semibold))
            Text(L("Scan this QR code with your phone to link Twitch, or open the link and enter the code."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray300)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(640))

            content

            HStack(spacing: Theme.px(16)) {
                Button(L("Cancel")) { cancel() }
                    .buttonStyle(SoftPillStyle())
                if case .error = phase {
                    Button(L("Try again")) { start() }
                        .buttonStyle(SoftPillStyle())
                }
            }
        }
        .padding(Theme.px(48))
        .frame(maxWidth: Theme.px(900))
        .onAppear { start() }
        .onDisappear { pollTask?.cancel() }
        .onExitCommand { cancel() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .requesting:
            ProgressView(L("Requesting a code…"))
                .font(Theme.font(Theme.base))
        case .finishing:
            ProgressView(L("Finishing Twitch sign-in…"))
                .font(Theme.font(Theme.base))
        case let .awaiting(code, url, _):
            HStack(alignment: .center, spacing: Theme.px(36)) {
                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Theme.px(240), height: Theme.px(240))
                        .padding(Theme.px(14))
                        .background(
                            RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                                .fill(.white)
                        )
                }
                VStack(alignment: .leading, spacing: Theme.px(12)) {
                    Text(code)
                        .font(Theme.font(44, .semibold))
                        .tracking(6)
                        .padding(.horizontal, Theme.px(28))
                        .padding(.vertical, Theme.px(16))
                        .background(
                            RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                                .fill(Theme.gray800)
                        )
                    Text(url)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(2)
                }
            }
        case let .error(message):
            Text(message)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray300)
                .multilineTextAlignment(.center)
        }
    }

    private func start() {
        pollTask?.cancel()
        phase = .requesting
        qrImage = nil
        pollTask = Task {
            do {
                let code = try await TwitchService.shared.beginDeviceCode()
                let expiresAt = Date().addingTimeInterval(code.expiresIn)
                let qrPayload = Self.qrPayload(for: code)
                qrImage = QRCodeImage.make(from: qrPayload)
                phase = .awaiting(
                    code: code.userCode,
                    url: code.verificationURI,
                    expiresAt: expiresAt
                )
                _ = try await TwitchService.shared.finishDeviceCode(code)
                phase = .finishing
                onLinked()
            } catch is CancellationError {
                // cancelled
            } catch {
                phase = .error(error.localizedDescription)
            }
        }
    }

    private func cancel() {
        pollTask?.cancel()
        onCancel()
    }

    /// URL scannable : page d’activation Twitch préremplie avec le code si possible.
    private static func qrPayload(for code: TwitchDeviceCode) -> String {
        if code.verificationURI.localizedCaseInsensitiveContains(code.userCode) {
            return code.verificationURI
        }
        guard var components = URLComponents(string: code.verificationURI) else {
            return code.verificationURI
        }
        var items = components.queryItems ?? []
        if !items.contains(where: { $0.name == "device-code" }) {
            items.append(URLQueryItem(name: "device-code", value: code.userCode))
        }
        components.queryItems = items
        return components.url?.absoluteString ?? code.verificationURI
    }
}
