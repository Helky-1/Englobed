import SwiftUI

struct MediaCardStyle: ButtonStyle {
    var cornerRadius: CGFloat = EnglobedTheme.Design.thumbnailRadius

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .mediaFocus(.card, cornerRadius: cornerRadius)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .zIndex(focused ? 1 : 0)
        }
    }
}
