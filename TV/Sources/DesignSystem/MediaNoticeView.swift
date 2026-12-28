import SwiftUI

struct MediaNoticeView: View {
    let title: String
    var showsProgress = false

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            if showsProgress {
                ProgressView()
                    .tint(EnglobedTheme.Design.accent)
            }
            Text(title)
                .font(EnglobedTheme.Design.font(.body, .medium))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, MediaTheme.controlHorizontalPadding)
        .padding(.vertical, EnglobedTheme.Design.space16)
        .frame(maxWidth: 760, alignment: .leading)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
    }
}
