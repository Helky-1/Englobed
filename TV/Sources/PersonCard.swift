import SwiftUI

struct PersonCard: View {
    let person: Person
    let url: URL?
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .center, spacing: EnglobedDesign.space24) {
            RefonteArtworkView(
                url: url,
                systemImage: "person.crop.circle",
                targetSize: nil,
                placeholderText: initials
            )
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(Circle())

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
        .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedDesign.columnSpacing)
        .focusable()
        .scaleEffect(focused && !reduceMotion ? EnglobedDesign.cardFocusScale : 1)
        .shadow(
            color: focused ? Color.black.opacity(EnglobedDesign.focusShadowOpacity) : .clear,
            radius: focused ? EnglobedDesign.focusShadowRadius : 0,
            y: focused ? EnglobedDesign.focusShadowY : 0
        )
        .zIndex(focused ? 1 : 0)
        .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: focused)
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
