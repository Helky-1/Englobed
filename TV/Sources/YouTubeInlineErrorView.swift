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
        HStack(spacing: Theme.px(16)) {
            Text(displayMessage)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
            Button(L("Try again"), action: onRetry)
                .buttonStyle(SoftPillStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
