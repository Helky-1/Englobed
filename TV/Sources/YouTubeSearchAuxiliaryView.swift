import SwiftUI

struct YouTubeSearchAuxiliaryView: View {
    let suggestions: [String]
    let history: [String]
    let suggestionsUnavailable: Bool
    let onSelect: (String) -> Void
    let onClearHistory: () -> Void
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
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
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !history.isEmpty {
                HStack(alignment: .center, spacing: EnglobedTheme.Design.space24) {
                    sectionTitle(L("Recent searches"))
                    Spacer(minLength: EnglobedTheme.Design.space24)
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
        }
        .focusSection()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            if !suggestions.isEmpty {
                Text(L("Suggestions"))
                    .font(EnglobedTheme.Design.font(.headline, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        onSelect(suggestion)
                    }
                    .frame(maxWidth: .infinity, minHeight: EnglobedTheme.Design.controlHeight, alignment: .leading)
                    .padding(.horizontal, EnglobedTheme.Design.space16)
                    .buttonStyle(MediaRowStyle())
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            }
            if !history.isEmpty {
                HStack {
                    Text(L("Recent searches"))
                        .font(EnglobedTheme.Design.font(.headline, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: EnglobedTheme.Design.space16)
                    Button(L("Clear history"), action: onClearHistory)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                }
                ForEach(history, id: \.self) { query in
                    Button(query) {
                        onSelect(query)
                    }
                    .frame(maxWidth: .infinity, minHeight: EnglobedTheme.Design.controlHeight, alignment: .leading)
                    .padding(.horizontal, EnglobedTheme.Design.space16)
                    .buttonStyle(MediaRowStyle())
                }
            }
        }
        .focusSection()
    }
}
