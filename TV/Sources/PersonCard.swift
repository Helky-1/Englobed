import SwiftUI

struct PersonCard: View {
    let person: Person
    let url: URL?

    var body: some View {
        VStack(alignment: .center, spacing: EnglobedDesign.space16) {
            RefonteArtworkView(
                url: url,
                systemImage: "person.crop.circle",
                targetSize: nil,
                placeholderText: initials
            )
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(Circle())
            .hoverEffect(.highlight)

            VStack(alignment: .center, spacing: EnglobedDesign.space8) {
                Text(person.name ?? "")
                    .font(EnglobedDesign.font(.body, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let role = person.role, !role.isEmpty {
                    Text(role)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .containerRelativeFrame(.horizontal, count: 8, spacing: EnglobedDesign.columnSpacing)
        .focusable()
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
