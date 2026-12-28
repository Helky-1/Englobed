import SwiftUI

struct YouTubeDescriptionView: View {
    let description: String
    @State private var isExpanded = false
    @Environment(\.youTubePresentationMode) private var presentation

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            if isExpanded {
                Text(description)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .frame(maxWidth: 960, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SectionPills(
                items: [
                    SectionPills.Item(
                        id: "description",
                        title: isExpanded ? L("Show less") : L("Show more")
                    )
                ],
                selectedID: nil,
                onSelect: { _ in toggle() }
            )
            .accessibilityLabel(Text(isExpanded ? L("Show less") : L("Show more")))
        }
        .frame(maxWidth: 960, alignment: .leading)
        .focusSection()
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(description)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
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
