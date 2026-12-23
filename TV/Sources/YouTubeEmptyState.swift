import SwiftUI

/// A friendly empty state with icon, title, and optional message.
struct YouTubeEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: Theme.px(16)) {
            Image(systemName: systemImage)
                .font(Theme.symbol(48))
                .foregroundStyle(Theme.gray500)
                .accessibilityHidden(true)
            Text(title)
                .font(Theme.font(Theme.lg, .semibold))
                .foregroundStyle(Theme.gray300)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: Theme.px(480))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.px(48))
        .padding(.horizontal, Theme.px(32))
    }
}
