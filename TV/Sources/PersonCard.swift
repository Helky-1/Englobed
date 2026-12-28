import SwiftUI

struct PersonCard: View {
    let person: Person
    let url: URL?
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .center, spacing: EnglobedTheme.Design.space24) {
            RefonteArtworkView(
                url: url,
                systemImage: "person.crop.circle",
                targetSize: nil,
                placeholderText: initials
            )
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(Circle())

            VStack(alignment: .center, spacing: EnglobedTheme.Design.space8) {
                Text(person.name ?? "")
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let role = person.role, !role.isEmpty {
                    Text(role)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedTheme.Design.columnSpacing) { width, _ in
            width
        }
        .focusable()
        .scaleEffect(focused && !reduceMotion ? EnglobedTheme.Design.cardFocusScale : 1)
        .shadow(
            color: focused ? Color.black.opacity(EnglobedTheme.Design.focusShadowOpacity) : .clear,
            radius: focused ? EnglobedTheme.Design.focusShadowRadius : 0,
            y: focused ? EnglobedTheme.Design.focusShadowY : 0
        )
        .zIndex(focused ? 1 : 0)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: focused)
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
