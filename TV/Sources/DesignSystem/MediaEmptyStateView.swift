import SwiftUI

struct MediaEmptyStateView: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space16) {
            Image(systemName: systemImage)
                .font(EnglobedTheme.Design.icon(48))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .accessibilityHidden(true)
            Text(title)
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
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
