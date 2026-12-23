import SwiftUI

struct YouTubeDescriptionView: View {
    let description: String
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(description)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray300)
                .lineLimit(isExpanded ? nil : 4)
                .frame(maxWidth: Theme.px(960), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .focusable()
            Button(isExpanded ? L("Show less") : L("Show more"), action: toggle)
                .buttonStyle(SoftPillStyle())
                .accessibilityLabel(Text(isExpanded ? L("Show less") : L("Show more")))
        }
        .frame(maxWidth: Theme.px(960), alignment: .leading)
        .focusSection()
    }

    private func toggle() {
        isExpanded.toggle()
    }
}
