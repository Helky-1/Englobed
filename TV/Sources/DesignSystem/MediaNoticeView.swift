import SwiftUI

struct MediaNoticeView: View {
    let title: String
    var showsProgress = false

    var body: some View {
        HStack(spacing: MediaTheme.contentSpacing) {
            if showsProgress {
                ProgressView()
                    .tint(MediaTheme.accent)
            }
            Text(title)
                .font(MediaTheme.font(.body, .medium))
                .foregroundStyle(MediaTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, MediaTheme.controlHorizontalPadding)
        .padding(.vertical, MediaTheme.contentSpacing)
        .frame(maxWidth: 760, alignment: .leading)
        .background(
            MediaTheme.surfaceElevated,
            in: .rect(cornerRadius: MediaTheme.cardCornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: MediaTheme.cardCornerRadius, style: .continuous)
                .stroke(MediaTheme.border, lineWidth: 1)
        }
    }
}
