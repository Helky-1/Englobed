import SwiftUI

struct YouTubeSearchBar: View {
    @Binding var text: String
    let isSearching: Bool
    let onSubmit: () -> Void
    let onClear: () -> Void
    let focusNamespace: Namespace.ID

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                TextField(L("Search YouTube"), text: $text)
                    .focused($isFocused)
                    .onSubmit(onSubmit)
                    .mediaTextField(isFocused: isFocused)
                    .frame(maxWidth: .infinity)
                    .prefersDefaultFocus(true, in: focusNamespace)
                    .accessibilityLabel(L("Search YouTube"))
                Button(L("Search"), action: onSubmit)
                    .buttonStyle(MediaButtonStyle(kind: .primary))
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
                if !text.isEmpty {
                    Button(L("Clear"), action: clear)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                }
            }
            Text(L("Dictation: hold the Siri button while this field is active."))
                .font(EnglobedTheme.Design.font(.caption1))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
        }
        .focusSection()
    }

    private func clear() {
        text = ""
        onClear()
        isFocused = true
    }
}
