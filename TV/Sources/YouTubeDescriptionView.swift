import SwiftUI

struct YouTubeDescriptionView: View {
    let description: String
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            if isExpanded {
                Text(description)
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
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

    private func toggle() {
        isExpanded.toggle()
    }
}
