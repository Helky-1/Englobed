import SwiftUI

struct MusicChooserPanel: View {
    let chooser: Chooser
    let done: () -> Void

    @FocusState private var focused: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
            OptionsPanel(title: chooser.title, onDismiss: done) {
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
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .task(id: chooser.id) {
            focused = chooser.current
        }
    }
}
