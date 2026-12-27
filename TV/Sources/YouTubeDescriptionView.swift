import SwiftUI

struct YouTubeDescriptionView: View {
    let description: String
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(description)
                .font(MediaTheme.font(.body))
                .foregroundStyle(MediaTheme.textSecondary)
                .lineLimit(isExpanded ? nil : 4)
                .frame(maxWidth: 960, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .focusable()
            Button(isExpanded ? L("Show less") : L("Show more"), action: toggle)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(isExpanded ? L("Show less") : L("Show more")))
        }
        .frame(maxWidth: 960, alignment: .leading)
        .focusSection()
    }

    private func toggle() {
        isExpanded.toggle()
    }
}
