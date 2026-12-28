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
    @FocusState private var focusedButton: ButtonFocus?

    private enum Phase {
        case requesting
        case awaiting(code: String, url: String, expiresAt: Date)
        case finishing
        case error(String)
    }

    private enum ButtonFocus: Hashable {
        case cancel
        case retry
    }

    var body: some View {
        ZStack {
            Color.clear.englobedGlass(
                shape: RoundedRectangle(
                    cornerRadius: EnglobedTheme.Design.panelRadius,
                    style: .continuous
                )
            )
            VStack(spacing: EnglobedTheme.Design.space24) {
                Text(L("Twitch"))
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                Text(L("Scan this QR code with your phone to link Twitch, or open the link and enter the code."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 800)
                    .fixedSize(horizontal: false, vertical: true)

                content

                HStack(spacing: EnglobedTheme.Design.space16) {
                    Button(L("Cancel"), role: .cancel) { cancel() }
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                        .focused($focusedButton, equals: .cancel)
                    if case .error = phase {
                        Button(L("Try again")) { start() }
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space8)
                            .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                            .focused($focusedButton, equals: .retry)
                    }
                }
                .focusSection()
            }
            .padding(EnglobedTheme.Design.space64)
        }
        .frame(maxWidth: 1100)
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .focusSection()
        .defaultFocus($focusedButton, .cancel)
        .accessibilityElement(children: .contain)
        .task(id: "device-flow") { start() }
        .onDisappear { pollTask?.cancel() }
        .onExitCommand { cancel() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .requesting:
            ProgressView(L("Requesting a code…"))
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .frame(minHeight: 360)
        case .finishing:
            ProgressView(L("Finishing Twitch sign-in…"))
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .frame(minHeight: 360)
        case let .awaiting(code, url, _):
            HStack(alignment: .center, spacing: EnglobedTheme.Design.space40) {
                HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
                    stepBadge(1)
                    if let qrImage {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 328, height: 328)
                            .padding(EnglobedTheme.Design.space16)
                            .background(
                                RoundedRectangle(
                                    cornerRadius: EnglobedTheme.Design.thumbnailRadius,
                                    style: .continuous
                                )
                                .fill(.white)
                            )
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    HStack(alignment: .top, spacing: EnglobedTheme.Design.space16) {
                        stepBadge(2)
                        Text(url)
                            .font(EnglobedTheme.Design.font(.caption1))
                            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
                        stepBadge(3)
                        Text(code)
                            .font(EnglobedTheme.Design.mono(.title2, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.primaryText)
                            .monospacedDigit()
                            .tracking(6)
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space16)
                            .background(
                                RoundedRectangle(
                                    cornerRadius: EnglobedTheme.Design.thumbnailRadius,
                                    style: .continuous
                                )
                                .fill(EnglobedTheme.Design.opaqueSurface)
                            )
                    }
                }
            }
        case let .error(message):
            Text(message)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.error)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 800, minHeight: 360)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stepBadge(_ number: Int) -> some View {
        Text("\(number)")
            .font(EnglobedTheme.Design.font(.caption1, .semibold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .frame(width: 40, height: 40)
            .background(Circle().fill(EnglobedTheme.Design.selection))
            .accessibilityHidden(true)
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
