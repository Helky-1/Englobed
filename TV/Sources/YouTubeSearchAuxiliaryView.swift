import SwiftUI

struct YouTubeSearchAuxiliaryView: View {
    let suggestions: [String]
    let history: [String]
    let suggestionsUnavailable: Bool
    let onSelect: (String) -> Void
    let onClearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            if !suggestions.isEmpty {
                Text(L("Suggestions"))
                    .font(Theme.font(Theme.base, .semibold))
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        onSelect(suggestion)
                    }
                    .buttonStyle(RowStyle())
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
            }
            if !history.isEmpty {
                HStack {
                    Text(L("Recent searches"))
                        .font(Theme.font(Theme.base, .semibold))
                    Spacer(minLength: Theme.px(12))
                    Button(L("Clear history"), action: onClearHistory)
                        .buttonStyle(SoftPillStyle())
                }
                ForEach(history, id: \.self) { query in
                    Button(query) {
                        onSelect(query)
                    }
                    .buttonStyle(RowStyle())
                }
            }
        }
        .focusSection()
    }
}
