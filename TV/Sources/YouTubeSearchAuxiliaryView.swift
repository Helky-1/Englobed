import SwiftUI

struct YouTubeSearchAuxiliaryView: View {
    let suggestions: [String]
    let history: [String]
    let suggestionsUnavailable: Bool
    let onSelect: (String) -> Void
    let onClearHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            if !suggestions.isEmpty {
                sectionTitle(L("Suggestions"))
                ForEach(suggestions, id: \.self) { suggestion in
                    ListRow(
                        title: suggestion,
                        systemImage: "magnifyingglass",
                        showsChevron: true,
                        action: { onSelect(suggestion) }
                    )
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !history.isEmpty {
                HStack(alignment: .center, spacing: EnglobedDesign.space24) {
                    sectionTitle(L("Recent searches"))
                    Spacer(minLength: EnglobedDesign.space24)
                    YouTubeRoadmapActionPill(
                        title: L("Clear history"),
                        id: "clear-search-history",
                        action: onClearHistory
                    )
                }
                ForEach(history, id: \.self) { query in
                    ListRow(
                        title: query,
                        systemImage: "clock",
                        showsChevron: true,
                        action: { onSelect(query) }
                    )
                }
            }
            Text(L("Dictation: hold the Siri button while this field is active."))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .focusSection()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(EnglobedDesign.font(.headline, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
