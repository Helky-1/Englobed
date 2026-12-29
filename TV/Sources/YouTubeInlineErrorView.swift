import SwiftUI

struct YouTubeInlineErrorView: View {
    let message: String
    let onRetry: () -> Void
    var showsOfflineState = true

    @Bindable private var reachability = NetworkReachability.shared

    private var isOffline: Bool {
        showsOfflineState && !reachability.isOnline
    }

    private var displayMessage: String {
        isOffline ? L("You're offline. Check the network and try again.") : message
    }

    var body: some View {
        ListRow(
            title: L("Try again"),
            subtitle: displayMessage,
            systemImage: isOffline ? "wifi.slash" : "exclamationmark.triangle",
            action: onRetry
        )
    }
}
