import SwiftUI

struct SettingsChooserPanel: View {
    let chooser: Chooser
    let done: () -> Void

    @FocusState private var focused: String?

    var body: some View {
        SettingsPanel(done: done, usesGlass: false, maxWidth: 800) {
            VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                Text(chooser.title)
                    .font(EnglobedDesign.font(.title3, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedDesign.space8) {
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
        .foregroundStyle(EnglobedDesign.primaryText)
        .task(id: chooser.id) {
            focused = chooser.current
        }
    }
}
