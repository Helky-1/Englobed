import SwiftUI

struct YouTubeInlineErrorView: View {
    let message: String
    let onRetry: () -> Void
    var showsOfflineState = true

    @Bindable private var reachability = NetworkReachability.shared

    private var displayMessage: String {
        showsOfflineState && !reachability.isOnline
            ? L("You're offline. Check the network and try again.")
            : message
    }

    var body: some View {
        MediaErrorView(message: displayMessage, retryTitle: L("Try again"), onRetry: onRetry)
    }
}
