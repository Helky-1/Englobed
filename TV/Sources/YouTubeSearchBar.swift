import SwiftUI

struct YouTubeSearchBar: View {
    @Binding var text: String
    let isSearching: Bool
    let onSubmit: () -> Void
    let onClear: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Theme.px(12)) {
            TextField(L("Search YouTube"), text: $text)
                .focused($isFocused)
                .onSubmit(onSubmit)
                .padding(.horizontal, Theme.px(16))
                .frame(height: Theme.px(52))
                .frame(maxWidth: .infinity)
                .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .stroke(isFocused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                }
                .accessibilityLabel(L("Search YouTube"))
            Button(L("Search"), action: onSubmit)
                .buttonStyle(PrimaryPillStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
            if !text.isEmpty {
                Button(L("Clear"), action: clear)
                    .buttonStyle(SoftPillStyle())
            }
        }
        .focusSection()
    }

    private func clear() {
        text = ""
        onClear()
        isFocused = true
    }
}
