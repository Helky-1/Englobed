import SwiftUI
import TwitchKit

/// Device Flow Twitch : code + URL d’activation.
struct TwitchLinkView: View {
    var onLinked: () -> Void
    var onCancel: () -> Void

    @State private var phase: Phase = .requesting
    @State private var pollTask: Task<Void, Never>?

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
            Text(L("Open the link on your phone and enter the code."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray300)
                .multilineTextAlignment(.center)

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
            VStack(spacing: Theme.px(16)) {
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
        pollTask = Task {
            do {
                let code = try await TwitchService.shared.beginDeviceCode()
                let expiresAt = Date().addingTimeInterval(code.expiresIn)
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
}
