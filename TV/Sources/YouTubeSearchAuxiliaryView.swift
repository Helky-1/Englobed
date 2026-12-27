import SwiftUI

struct YouTubeSearchAuxiliaryView: View {
    let suggestions: [String]
    let history: [String]
    let suggestionsUnavailable: Bool
    let onSelect: (String) -> Void
    let onClearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.cardSpacing) {
            if !suggestions.isEmpty {
                Text(L("Suggestions"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        onSelect(suggestion)
                    }
                    .frame(maxWidth: .infinity, minHeight: MediaTheme.controlHeight, alignment: .leading)
                    .padding(.horizontal, MediaTheme.contentSpacing)
                    .buttonStyle(MediaRowStyle())
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(MediaTheme.font(.metadata))
                    .foregroundStyle(MediaTheme.textTertiary)
            }
            if !history.isEmpty {
                HStack {
                    Text(L("Recent searches"))
                        .font(MediaTheme.font(.sectionTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
                    Spacer(minLength: MediaTheme.contentSpacing)
                    Button(L("Clear history"), action: onClearHistory)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                }
                ForEach(history, id: \.self) { query in
                    Button(query) {
                        onSelect(query)
                    }
                    .frame(maxWidth: .infinity, minHeight: MediaTheme.controlHeight, alignment: .leading)
                    .padding(.horizontal, MediaTheme.contentSpacing)
                    .buttonStyle(MediaRowStyle())
                }
            }
        }
        .focusSection()
    }
}
