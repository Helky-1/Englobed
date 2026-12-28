import SwiftUI

struct MediaEmptyStateView: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: MediaTheme.contentSpacing) {
            Image(systemName: systemImage)
                .font(MediaTheme.mediaSymbol(48))
                .foregroundStyle(MediaTheme.textTertiary)
                .accessibilityHidden(true)
            Text(title)
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textSecondary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(MediaTheme.font(.body))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
        .padding(.horizontal, 32)
    }
}
