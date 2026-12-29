import SwiftUI

struct YouTubeInlineErrorView: View {
    let message: String
    let onRetry: () -> Void
    var showsOfflineState = true
    var presentation: YouTubePresentationMode = .legacy

    @Bindable private var reachability = NetworkReachability.shared

    private var isOffline: Bool {
        showsOfflineState && !reachability.isOnline
    }

    private var displayMessage: String {
        isOffline ? L("You're offline. Check the network and try again.") : message
    }

    var body: some View {
        if presentation == .roadmap {
            ListRow(
                title: L("Try again"),
                subtitle: displayMessage,
                systemImage: isOffline ? "wifi.slash" : "exclamationmark.triangle",
                action: onRetry
            )
        } else {
            MediaErrorView(
                message: displayMessage,
                retryTitle: L("Try again"),
                onRetry: onRetry,
                systemImage: isOffline ? "wifi.slash" : "exclamationmark.triangle"
            )
        }
    }
}
