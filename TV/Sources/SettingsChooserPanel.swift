import SwiftUI

struct SettingsChooserPanel: View {
    let chooser: Chooser
    let done: () -> Void

    @FocusState private var focused: String?

    var body: some View {
        SettingsPanel(done: done, usesGlass: false, maxWidth: 800) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                Text(chooser.title)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        ForEach(chooser.options, id: \.value) { option in
                            ListRow(
                                title: option.label,
                                isSelected: option.value == chooser.current,
                                action: {
                                    chooser.choose(option.value)
                                    done()
                                }
                            )
                            .focused($focused, equals: option.value)
                        }
                    }
                }
                .frame(maxHeight: 620)
                .scrollClipDisabled()
            }
            .frame(maxWidth: 720)
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .task(id: chooser.id) {
            focused = chooser.current
        }
    }
}
