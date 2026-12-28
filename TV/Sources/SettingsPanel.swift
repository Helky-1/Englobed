import SwiftUI

struct SettingsPanel<Content: View>: View {
    let done: () -> Void
    let usesGlass: Bool
    let maxWidth: CGFloat
    let showsClose: Bool
    @ViewBuilder let content: () -> Content

    @Namespace private var scope

    init(
        done: @escaping () -> Void,
        usesGlass: Bool = true,
        maxWidth: CGFloat = 1100,
        showsClose: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.done = done
        self.usesGlass = usesGlass
        self.maxWidth = maxWidth
        self.showsClose = showsClose
        self.content = content
    }

    var body: some View {
        ZStack {
            SettingsScrim()
            VStack(spacing: EnglobedTheme.Design.space24) {
                if showsClose {
                    HStack {
                        Spacer(minLength: 0)
                        Button(L("Fermer"), action: done)
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space8)
                            .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                            .prefersDefaultFocus(true, in: scope)
                    }
                }
                content()
            }
            .padding(usesGlass ? EnglobedTheme.Design.space64 : EnglobedTheme.Design.space40)
            .frame(maxWidth: maxWidth, maxHeight: 900)
            .background { panelBackground }
        }
        .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .focusScope(scope)
        .focusSection()
        .onExitCommand(perform: done)
    }

    @ViewBuilder
    private var panelBackground: some View {
        let shape = RoundedRectangle(
            cornerRadius: EnglobedTheme.Design.panelRadius,
            style: .continuous
        )
        if usesGlass {
            Color.clear.englobedGlass(shape: shape)
        } else {
            shape
                .fill(EnglobedTheme.Design.opaqueSurface)
                .overlay {
                    shape.stroke(EnglobedTheme.Design.border, lineWidth: 1)
                }
        }
    }
}
