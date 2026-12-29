import SwiftUI

struct PersonCard: View {
    @FocusState private var isPortraitFocused: Bool

    let person: Person
    let url: URL?

    private let portraitSize = CGSize(width: 200, height: 200)
    private let textHeight: CGFloat = 144

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            RefonteArtworkView(
                url: url,
                systemImage: "person.crop.circle",
                targetSize: portraitSize,
                placeholderText: initials,
                isAccessibilityHidden: false
            )
            .frame(width: portraitSize.width, height: portraitSize.height)
            .clipShape(Circle())
            .hoverEffect(.highlight)
            .focusable()
            .focused($isPortraitFocused)
            .accessibilityLabel(Text(accessibilityLabel))

            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                Text(person.name ?? "")
                    .font(EnglobedDesign.font(.body, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let role = person.role, !role.isEmpty {
                    Text(role)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(width: portraitSize.width, height: textHeight, alignment: .topLeading)
            .accessibilityHidden(true)
        }
        .frame(width: portraitSize.width, alignment: .leading)
    }

    private var accessibilityLabel: String {
        [person.name, person.role].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
